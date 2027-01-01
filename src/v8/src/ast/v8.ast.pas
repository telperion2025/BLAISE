{ v8.ast - the syntax tree of a script, its variables, and the scopes in which they are. After Chromium 150's
  v8/src/ast/ast.*, variables.*, scopes.*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here:
  - The three are one unit, as each needs the others. What scopes do is in v8.scopes.inc.
  - What the original's nodes keep in bits are fields. A node is made by its constructor, so the factory has only what
    does more than that.
  - Inner functions are always parsed completely, as there is no preparser. So nothing of what it finds out is kept,
    and nothing has to move from one zone to another.
  - A scope that is there from an earlier compilation asks TScopeInfo about its variables.
  - What is only for asm.js, for the debugger and for accessor in classes, which is switched off, is not there. }
unit v8.ast;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast_value_factory, v8.elements_kind, v8.globals, v8.message_template, v8.modules,
  v8.pending_compilation_error_handler, v8.regexp_flags, v8.runtime, v8.scanner, v8.token, v8.zone;

type
  TScope = class;
  TDeclarationScope = class;
  TModuleScope = class;
  TClassScope = class;
  TVariable = class;
  TExpression = class;
  TLiteral = class;
  TMaterializedLiteral = class;
  TFunctionLiteral = class;
  TVariableProxy = class;

  TAstStringList = TZoneList<TAstRawString>;
  PAstStringList = ^TAstStringList;

  { --- variables --- }

  { what is known of whether its first value must be waited for, for those of an earlier compilation }
  THoleCheckState = (kUncached, kForce, kSkip);
  THoleInitialization = (kHasHoleCheckUseInDifferentClosureScope, kHasHoleCheckUseInSameClosureScope);
  THoleInitializations = set of THoleInitialization;

  { a variable, a parameter or a hidden value of a scope }
  TVariable = class(TZoneObject)
  private
    FScope: TScope;
    FName: TAstRawString;
    FLocalIfNotShadowed: TVariable;
    { the place in the script behind which it certainly has a value }
    FIndex, FInitializerPosition: LongInt;
    FMode: TVariableMode;
    FKind: TVariableKind;
    FLocation: TVariableLocation;
    FInitializationFlag: TInitializationFlag;
    FMaybeAssigned: TMaybeAssignedFlag;
    FIsStatic, FHasForcedContextAllocation, FIsUsed: Boolean;
    FHoleInitialization: THoleInitializations;
    FHoleCheckState: THoleCheckState;
    FHoleCheckBitmapIndex: Byte;
  public
    constructor Create(AScope: TScope; AName: TAstRawString; AMode: TVariableMode; AKind: TVariableKind;
      AInitializationFlag: TInitializationFlag;
      AMaybeAssigned: TMaybeAssignedFlag = TMaybeAssignedFlag.kNotAssigned; AIsStatic: Boolean = False);
    procedure ForceContextAllocation;
    procedure SetIsUsed; inline;
    procedure SetMaybeAssigned;
    procedure ClearMaybeAssigned; inline;
    function RequiresBrandCheck: Boolean; inline;
    function IsUnallocated: Boolean; inline;
    function IsParameter: Boolean; inline;
    function IsStackLocal: Boolean; inline;
    function IsStackAllocated: Boolean; inline;
    function IsContextSlot: Boolean; inline;
    function IsLookupSlot: Boolean; inline;
    function IsGlobalObjectProperty: Boolean;
    { let or const at the top of a script of the console }
    function IsReplGlobal: Boolean;
    function IsDynamic: Boolean; inline;
    { must it be marked as without a value when its scope begins? Known once scopes are analysed }
    function BindingNeedsInit: Boolean;
    procedure ForceHoleInitialization(Flags: THoleInitializations);
    { false for the name of a function within itself, in sloppy mode }
    function ThrowOnConstAssignment(LanguageMode: TLanguageMode): Boolean; inline;
    function IsThis: Boolean; inline;
    function IsSloppyBlockFunction: Boolean; inline;
    function HasLocalIfNotShadowed: Boolean; inline;
    function IsReceiver: Boolean; inline;
    { of a variable of a module: does it go out, or come in? }
    function IsExport: Boolean; inline;
    procedure AllocateTo(ALocation: TVariableLocation; AIndex: LongInt);
    procedure MakeParameterNonSimple;
    property Scope: TScope read FScope write FScope;
    property Name: TAstRawString read FName;
    property Mode: TVariableMode read FMode write FMode;
    property Kind: TVariableKind read FKind;
    property Location: TVariableLocation read FLocation;
    property Index: LongInt read FIndex;
    property InitializationFlag: TInitializationFlag read FInitializationFlag;
    property InitializerPosition: LongInt read FInitializerPosition write FInitializerPosition;
    property MaybeAssigned: TMaybeAssignedFlag read FMaybeAssigned;
    property IsStatic: Boolean read FIsStatic write FIsStatic;
    property HasForcedContextAllocation: Boolean read FHasForcedContextAllocation;
    property IsUsed: Boolean read FIsUsed;
    property HoleInitialization: THoleInitializations read FHoleInitialization;
    { of a dynamic one: which one it is if no eval and no with has another of that name }
    property LocalIfNotShadowed: TVariable read FLocalIfNotShadowed write FLocalIfNotShadowed;
    { the bit for it while code is made, or 0 }
    property HoleCheckBitmapIndex: Byte read FHoleCheckBitmapIndex write FHoleCheckBitmapIndex;
  end;

  { by their names, and in the order in which they were added }
  TVariableMap = record
  private
    FItems: TZoneList<TVariable>;
    { where they are in FItems, + 1, by their hashes. nil while there are few }
    FTable: PLongInt;
    FTableMask: LongWord;
    procedure AddToTable(Index: LongInt);
    procedure MakeTable;
    function GetItem(Index: LongInt): TVariable; inline;
  public
    function Declare(Scope: TScope; Name: TAstRawString; Mode: TVariableMode; Kind: TVariableKind;
      InitializationFlag: TInitializationFlag; MaybeAssigned: TMaybeAssignedFlag; IsStatic: Boolean;
      out WasAdded: Boolean): TVariable;
    function Lookup(Name: TAstRawString): TVariable;
    procedure Remove(Variable: TVariable);
    procedure RemoveDynamic;
    { instead of the one with that name }
    procedure Add(Variable: TVariable);
    function Count: LongInt; inline;
    property Items[Index: LongInt]: TVariable read GetItem; default;
  end;

  { --- nodes --- }

  { the order matters, as groups are found by their first and last kind }
  TNodeType = (kVariableDeclaration, kFunctionDeclaration,
    kDoWhileStatement, kWhileStatement, kForStatement, kForInStatement, kForOfStatement,
    kBlock, kSwitchStatement,
    kExpressionStatement, kEmptyStatement, kSloppyBlockFunctionStatement, kIfStatement, kContinueStatement,
    kBreakStatement, kReturnStatement, kWithStatement, kTryCatchStatement, kTryFinallyStatement, kDebuggerStatement,
    kInitializeClassMembersStatement, kInitializeClassStaticElementsStatement,
    kRegExpLiteral, kObjectLiteral, kArrayLiteral,
    kAssignment, kAwait, kBinaryOperation, kNaryOperation, kCall, kSuperCallForwardArgs, kCallNew, kCallRuntime,
    kClassLiteral, kCompareOperation, kCompoundAssignment, kConditionalChain, kConditional, kCountOperation,
    kEmptyParentheses, kFunctionLiteral, kGetTemplateObject, kImportCallExpression, kLiteral, kNativeFunctionLiteral,
    kOptionalChain, kProperty, kSpread, kSuperCallReference, kSuperPropertyReference, kTemplateLiteral,
    kThisExpression, kThrow, kUnaryOperation, kVariableProxy, kYield, kYieldStar,
    { of a script with an error }
    kFailureExpression);

  { what is common to all of the tree. Nodes live in a zone and are never freed one by one }
  TAstNode = class(TZoneObject)
  private
    FNodeType: TNodeType;
    { where it is in the script, for messages }
    FPosition: LongInt;
  public
    constructor Create(ANodeType: TNodeType; APosition: LongInt);
    function IsIterationStatement: Boolean; inline;
    function IsLiteral: Boolean; inline;
    function IsProperty: Boolean; inline;
    function IsVariableProxy: Boolean; inline;
    function IsAssignment: Boolean; inline;
    function IsFunctionLiteral: Boolean; inline;
    function IsClassLiteral: Boolean; inline;
    function IsFailureExpression: Boolean; inline;
    function IsSpread: Boolean; inline;
    function IsEmptyStatement: Boolean; inline;
    property NodeType: TNodeType read FNodeType;
    property Position: LongInt read FPosition;
  end;

  { does something }
  TStatement = class(TAstNode)
  end;

  { has a value }
  TExpression = class(TAstNode)
  private
    { (a), as (a) = function gives no name, and (a, b) is needed for => }
    FIsParenthesized: Boolean;
  public
    function IsValidReferenceExpression: Boolean;
    function IsPrivateName: Boolean;
    function ToBooleanIsTrue: Boolean;
    function ToBooleanIsFalse: Boolean;
    { a string that is not the number of an element }
    function IsPropertyName: Boolean;
    { a function or class without a name of its own }
    function IsAnonymousFunctionDefinition: Boolean;
    function IsConciseMethodDefinition: Boolean;
    function IsAccessorFunctionDefinition: Boolean;
    function IsSmiLiteral: Boolean;
    function IsNumberLiteral: Boolean;
    function IsStringLiteral: Boolean;
    function IsConsStringLiteral: Boolean;
    function IsNullLiteral: Boolean;
    function IsBooleanLiteral: Boolean;
    function IsTheHoleLiteral: Boolean;
    { also the global variable, whose value cannot be another }
    function IsUndefinedLiteral: Boolean;
    function IsNullOrUndefinedLiteral: Boolean;
    function IsLiteralButNotNullOrUndefined: Boolean;
    function IsCompileTimeValue: Boolean;
    { an array or an object, which can also be what is assigned to }
    function IsPattern: Boolean; inline;
    { nil if it is none }
    function AsMaterializedLiteral: TMaterializedLiteral; inline;
    procedure MarkParenthesized; inline;
    procedure ClearParenthesized; inline;
    property IsParenthesized: Boolean read FIsParenthesized;
  end;

  TStatementList = TZoneList<TStatement>;
  TExpressionList = TZoneList<TExpression>;

  { what break can leave }
  TBreakableStatement = class(TStatement)
  end;

  { what is in braces, or several statements that the parser has made of one }
  TBlock = class(TBreakableStatement)
  private
    FScope: TScope;
    { what it calculates does not count as the value of a script }
    FIgnoreCompletionValue, FIsBreakable, FIsInitializationBlockForParameters: Boolean;
  public
    Statements: TStatementList;
    constructor Create(AIgnoreCompletionValue: Boolean; AIsBreakable: Boolean = False); overload;
    constructor Create(AIgnoreCompletionValue: Boolean; const AStatements: TStatementList); overload;
    constructor CreateForParameters(const AStatements: TStatementList);
    property Scope: TScope read FScope write FScope;
    property IgnoreCompletionValue: Boolean read FIgnoreCompletionValue;
    property IsBreakable: Boolean read FIsBreakable;
    property IsInitializationBlockForParameters: Boolean read FIsInitializationBlockForParameters;
  end;

  { the place where a variable comes into being }
  TDeclaration = class(TAstNode)
  private
    FVariable: TVariable;
  public
    property Variable: TVariable read FVariable write FVariable;
  end;

  TVariableDeclaration = class(TDeclaration)
  private
    FNestedScope: TScope;
  public
    constructor Create(APosition: LongInt; ANestedScope: TScope = nil);
    { of a var within a block, that block }
    property NestedScope: TScope read FNestedScope;
  { with its function, which is made when the scope begins }
  end;

  TFunctionDeclaration = class(TDeclaration)
  private
    FFunction: TFunctionLiteral;
  public
    constructor Create(AFunction: TFunctionLiteral; APosition: LongInt);
    property FunctionLiteral: TFunctionLiteral read FFunction;
  end;

  { the loops }
  TIterationStatement = class(TBreakableStatement)
  private
    FBody: TStatement;
  public
    property Body: TStatement read FBody write FBody;
  end;

  TDoWhileStatement = class(TIterationStatement)
  private
    FCondition: TExpression;
  public
    constructor Create(APosition: LongInt);
    procedure Initialize(ACondition: TExpression; ABody: TStatement);
    property Condition: TExpression read FCondition;
  end;

  TWhileStatement = class(TIterationStatement)
  private
    FCondition: TExpression;
  public
    constructor Create(APosition: LongInt);
    procedure Initialize(ACondition: TExpression; ABody: TStatement);
    property Condition: TExpression read FCondition;
  end;

  TForStatement = class(TIterationStatement)
  private
    FInit, FNext: TStatement;
    FCondition: TExpression;
  public
    constructor Create(APosition: LongInt);
    { each may be nil }
    procedure Initialize(AInit: TStatement; ACondition: TExpression; ANext, ABody: TStatement);
    property Init: TStatement read FInit;
    property Condition: TExpression read FCondition;
    property Next: TStatement read FNext;
  end;

  { for in goes through names, for of through values }
  TVisitMode = (ENUMERATE, ITERATE);

  TForEachStatement = class(TIterationStatement)
  private
    FEach, FSubject: TExpression;
    FSubjectScope: TScope;
  public
    procedure Initialize(AEach, ASubject: TExpression; ABody: TStatement; ASubjectScope: TScope);
    property Each: TExpression read FEach;
    property Subject: TExpression read FSubject;
    { a hidden scope around what is gone through, or nil }
    property SubjectScope: TScope read FSubjectScope;
  end;

  TForInStatement = class(TForEachStatement)
  public
    constructor Create(APosition: LongInt);
  end;

  TForOfStatement = class(TForEachStatement)
  private
    FIsAsync: Boolean;
  public
    constructor Create(APosition: LongInt; AIsAsync: Boolean);
    { for await }
    property IsAsync: Boolean read FIsAsync;
  end;

  TExpressionStatement = class(TStatement)
  private
    FExpression: TExpression;
  public
    constructor Create(AExpression: TExpression; APosition: LongInt);
    property Expression: TExpression read FExpression write FExpression;
  end;

  TDebuggerStatement = class(TStatement)
  public
    constructor Create(APosition: LongInt);
  end;

  TContinueStatement = class(TStatement)
  private
    FTarget: TIterationStatement;
  public
    constructor Create(ATarget: TIterationStatement; APosition: LongInt);
    property Target: TIterationStatement read FTarget;
  end;

  TBreakStatement = class(TStatement)
  private
    FTarget: TBreakableStatement;
  public
    constructor Create(ATarget: TBreakableStatement; APosition: LongInt);
    property Target: TBreakableStatement read FTarget;
  end;

  { an async function gives back a promise. The last one is for a return that is not in the script }
  TReturnType = (kNormal, kAsyncReturn, kSyntheticAsyncReturn);

  TReturnStatement = class(TStatement)
  private
    FExpression: TExpression;
    FReturnType: TReturnType;
    FEndPosition: LongInt;
  public
    const
      { the one of the function }
      kFunctionLiteralReturnPosition = -2;
    constructor Create(AExpression: TExpression; AReturnType: TReturnType; APosition: LongInt;
      AEndPosition: LongInt = kFunctionLiteralReturnPosition);
    property Expression: TExpression read FExpression;
    property ReturnType: TReturnType read FReturnType;
    property EndPosition: LongInt read FEndPosition;
  end;

  TWithStatement = class(TStatement)
  private
    FScope: TScope;
    FExpression: TExpression;
    FStatement: TStatement;
  public
    constructor Create(AScope: TScope; AExpression: TExpression; AStatement: TStatement; APosition: LongInt);
    property Scope: TScope read FScope;
    property Expression: TExpression read FExpression;
    property Statement: TStatement read FStatement write FStatement;
  end;

  { case and the statements up to the next one }
  TCaseClause = class(TZoneObject)
  private
    FCaseLabel: TExpression;
  public
    Statements: TStatementList;
    constructor Create(ALabel: TExpression; const AStatements: TStatementList);
    { nil for default }
    property CaseLabel: TExpression read FCaseLabel;
  end;

  TSwitchStatement = class(TBreakableStatement)
  private
    FTag: TExpression;
  public
    Cases: TZoneList<TCaseClause>;
    constructor Create(ATag: TExpression; APosition: LongInt);
    property Tag: TExpression read FTag write FTag;
  end;

  { the else is an empty statement if there is none }
  TIfStatement = class(TStatement)
  private
    FCondition: TExpression;
    FThenStatement, FElseStatement: TStatement;
  public
    constructor Create(ACondition: TExpression; AThenStatement, AElseStatement: TStatement; APosition: LongInt);
    { these two are not empty }
    function HasThenStatement: Boolean;
    function HasElseStatement: Boolean;
    property Condition: TExpression read FCondition;
    property ThenStatement: TStatement read FThenStatement write FThenStatement;
    property ElseStatement: TStatement read FElseStatement write FElseStatement;
  end;

  { try with one of its two ends }
  TTryStatement = class(TStatement)
  private
    FTryBlock: TBlock;
  public
    property TryBlock: TBlock read FTryBlock write FTryBlock;
  end;

  TTryCatchStatement = class(TTryStatement)
  private
    FScope: TScope;
    FCatchBlock: TBlock;
    FCatchPrediction: TCatchPrediction;
  public
    constructor Create(ATryBlock: TBlock; AScope: TScope; ACatchBlock: TBlock; ACatchPrediction: TCatchPrediction;
      APosition: LongInt);
    function GetCatchPrediction(Outer: TCatchPrediction): TCatchPrediction;
    { is the message of the exception to be forgotten, as it is not thrown on? }
    function ShouldClearException(Outer: TCatchPrediction): Boolean;
    function IsTryCatchForAsync: Boolean;
    { nil if the exception has no name }
    property Scope: TScope read FScope;
    property CatchBlock: TBlock read FCatchBlock write FCatchBlock;
  end;

  TTryFinallyStatement = class(TTryStatement)
  private
    FFinallyBlock: TBlock;
  public
    constructor Create(ATryBlock, AFinallyBlock: TBlock; APosition: LongInt);
    property FinallyBlock: TBlock read FFinallyBlock write FFinallyBlock;
  end;

  { stands for a function in a block in sloppy mode. If a var is to have it too, it is that assignment }
  TSloppyBlockFunctionStatement = class(TStatement)
  private
    FVariable: TVariable;
    FStatement: TStatement;
    FInit: TToken;
  public
    constructor Create(APosition: LongInt; AVariable: TVariable; AInit: TToken; AStatement: TStatement);
    function Scope: TScope; inline;
    function Name: TAstRawString; inline;
    property Statement: TStatement read FStatement write FStatement;
    property Variable: TVariable read FVariable;
    property Init: TToken read FInit;
  end;

  { the two kinds of numbers come first }
  TLiteralType = (kSmi, kHeapNumber, kBigInt, kString, kConsString, kBoolean, kUndefined, kNull, kTheHole);

  { a value that is written in the script }
  TLiteral = class(TExpression)
  private
    FLiteralType: TLiteralType;
    FBoolean: Boolean;
    FSmi: LongInt;
    FNumber: Double;
    { a TAstRawString or a TAstConsString }
    FString: TZoneObject;
  public
    constructor CreateSmi(Value, APosition: LongInt);
    constructor CreateNumber(Value: Double; APosition: LongInt);
    { as it is written, without n }
    constructor CreateBigInt(Value: TAstRawString; APosition: LongInt);
    constructor CreateString(Value: TAstRawString; APosition: LongInt);
    constructor CreateConsString(Value: TAstConsString; APosition: LongInt);
    constructor CreateBoolean(Value: Boolean; APosition: LongInt);
    { undefined, null or the hole }
    constructor CreateOddball(ALiteralType: TLiteralType; APosition: LongInt);
    function IsPropertyName: Boolean;
    function IsNumber: Boolean; inline;
    function AsNumber: Double;
    function AsRawString: TAstRawString; inline;
    function AsConsString: TAstConsString; inline;
    function ToUint32(out Value: LongWord): Boolean;
    function AsArrayIndex(out Value: LongWord): Boolean;
    function ToBooleanIsTrue: Boolean;
    { of strings and numbers: do they name the same property? }
    function Hash: LongWord;
    function Match(Other: TLiteral): Boolean;
    property LiteralType: TLiteralType read FLiteralType;
    property SmiValue: LongInt read FSmi;
    property BooleanValue: Boolean read FBoolean;
  end;

  { makes a new object each time that it is reached }
  TMaterializedLiteral = class(TExpression)
  public
    { made of nothing but constants and such literals }
    function IsSimple: Boolean;
    function NeedsInitialAllocationSite: Boolean;
    procedure InitDepthAndFlags;
  end;

  TRegExpLiteral = class(TMaterializedLiteral)
  private
    { an own object for each use, although it is compiled once }
    FPattern: TAstRawString;
    FFlags: TRegExpFlags;
  public
    constructor Create(APattern: TAstRawString; AFlags: TRegExpFlags; APosition: LongInt);
    property Pattern: TAstRawString read FPattern;
    property Flags: TRegExpFlags read FFlags;
  end;

  { are there arrays or objects within it? }
  TLiteralDepth = (kUninitialized, kShallow, kNotShallow);

  { what the original has in LiteralBoilerplateBuilder is here too }
  TAggregateLiteral = class(TMaterializedLiteral)
  private
    FDepth: TLiteralDepth;
    { is it to be kept in mind which kind of objects comes from here? }
    FIsSimple, FNeedsInitialAllocationSite: Boolean;
  public
    const
      { bits that the runtime functions take }
      kIsShallow = 1;
      kDisableMementos = 2;
      kNeedsInitialAllocationSite = 4;
    function ComputeFlags(DisableMementos: Boolean = False): LongInt; virtual;
    { without others within it }
    function IsShallow: Boolean; inline;
    property Depth: TLiteralDepth read FDepth;
  end;

  { one property in the braces of an object or a class }
  TLiteralProperty = class(TZoneObject)
  private
    FKey, FValue: TExpression;
    FIsComputedName: Boolean;
  public
    { the function gets its name from the property when that is known }
    function NeedsSetFunctionName: Boolean;
    property Key: TExpression read FKey;
    property Value: TExpression read FValue;
    { it is in brackets }
    property IsComputedName: Boolean read FIsComputedName;
  end;

  { the kind says how it is stored }
  TObjectLiteralPropertyKind = (CONSTANT, COMPUTED, MATERIALIZED_LITERAL, GETTER, SETTER, PROTOTYPE, SPREAD);

  TObjectLiteralProperty = class(TLiteralProperty)
  private
    FKind: TObjectLiteralPropertyKind;
    FEmitStore, FIsFirstInstanceOfKey, FIsComplementaryAccessorCandidate: Boolean;
    { where the last one with this name is }
    FLastInstanceIndex: LongInt;
  public
    constructor Create(AKey, AValue: TExpression; AKind: TObjectLiteralPropertyKind; AIsComputedName: Boolean);
      overload;
    { of the kind that is seen from the value }
    constructor Create(Factory: TAstValueFactory; AKey, AValue: TExpression; AIsComputedName: Boolean); overload;
    function IsCompileTimeValue: Boolean;
    function IsPrototype: Boolean; inline;
    function IsNullPrototype: Boolean; inline;
    property Kind: TObjectLiteralPropertyKind read FKind;
    { False if a later one has the same name }
    property EmitStore: Boolean read FEmitStore;
    property IsFirstInstanceOfKey: Boolean read FIsFirstInstanceOfKey;
    { of the first one: which one is the last? }
    property LastInstanceIndex: LongInt read FLastInstanceIndex;
  end;

  TObjectLiteral = class(TAggregateLiteral)
  private
    { the object itself, which super in its methods needs. Nil if none does }
    FHomeObject: TVariable;
    FBoilerplatePropertyCount: LongInt;
    FHasRestProperty, FHasElements, FFastElements, FHasNullPrototype: Boolean;
  public
    const
      kFastElements = 8;
      kHasNullPrototype = 16;
      { a table of names can only be copied up to this size }
      kMaximumClonedShallowObjectProperties = 4096 div 3 * 2;
    { those in the order of the script }
    var
      Properties: TZoneList<TObjectLiteralProperty>;
    constructor Create(const AProperties: TZoneList<TObjectLiteralProperty>; ABoilerplatePropertyCount,
      APosition: LongInt; AHasRestProperty: Boolean; AHomeObject: TVariable);
    { finds which ones need not be stored, as the same name comes again }
    procedure CalculateEmitStore;
    procedure InitDepthAndFlags;
    function ComputeFlags(DisableMementos: Boolean = False): LongInt; override;
    { the part of the flags that the description of the object keeps }
    function EncodeLiteralType: LongInt;
    function IsEmpty: Boolean;
    function IsEmptyObjectLiteral: Boolean;
    function IsFastCloningSupported: Boolean;
    property HomeObject: TVariable read FHomeObject;
    { those before the first name that has to be computed }
    property BoilerplatePropertyCount: LongInt read FBoilerplatePropertyCount;
    property HasRestProperty: Boolean read FHasRestProperty;
    property HasElements: Boolean read FHasElements;
    property HasNullPrototype: Boolean read FHasNullPrototype;
  end;

  TArrayLiteral = class(TAggregateLiteral)
  private
    FFirstSpreadIndex: LongInt;
    FBoilerplateDescriptorKind: TElementsKind;
  public
    const
      { above this it is no small object any more }
      kMaximumClonedShallowArrayElements = (128 * 1024 - 32) div 8;
    var
      Values: TExpressionList;
    constructor Create(const AValues: TExpressionList; AFirstSpreadIndex, APosition: LongInt);
    procedure InitDepthAndFlags;
    function IsFastCloningSupported: Boolean;
    { -1 if there is no ... }
    property FirstSpreadIndex: LongInt read FFirstSpreadIndex;
    property BoilerplateDescriptorKind: TElementsKind read FBoilerplateDescriptorKind;
  end;

  { there is only one of it }
  TThisExpression = class(TExpression)
  public
    constructor Create(APosition: LongInt);
  end;

  { where a variable is used. Which one it is is found out when all is parsed }
  TVariableProxy = class(TExpression)
  private
    FName: TAstRawString;
    FVariable: TVariable;
    { what has to be known to find it and to check it }
    FIsAssigned, FIsRemovedFromUnresolved, FIsNewTarget, FIsHomeObject, FIsInsideTryCatch: Boolean;
    FHoleCheckMode: THoleCheckMode;
  public
    constructor Create(AVariable: TVariable; APosition: LongInt = kNoSourcePosition); overload;
    constructor Create(AName: TAstRawString; APosition: LongInt = kNoSourcePosition); overload;
    function Location: TScriptLocation;
    procedure SetIsAssigned;
    procedure ClearIsAssigned;
    function IsResolved: Boolean; inline;
    { a parameter is not used by being declared }
    procedure BindTo(AVariable: TVariable; MarkUsed: Boolean = True);
    property Name: TAstRawString read FName;
    property Variable: TVariable read FVariable;
    property IsAssigned: Boolean read FIsAssigned;
    property IsNewTarget: Boolean read FIsNewTarget write FIsNewTarget;
    { super. It is looked for beginning with the class or object, not where it is }
    property IsHomeObject: Boolean read FIsHomeObject write FIsHomeObject;
    property IsInsideTryCatch: Boolean read FIsInsideTryCatch write FIsInsideTryCatch;
    { it was no variable, or is none that is looked for in the usual way }
    property IsRemovedFromUnresolved: Boolean read FIsRemovedFromUnresolved write FIsRemovedFromUnresolved;
    property HoleCheckMode: THoleCheckMode read FHoleCheckMode write FHoleCheckMode;
  end;

  { around all that is left out if there is nothing before ?. }
  TOptionalChain = class(TExpression)
  private
    FExpression: TExpression;
  public
    constructor Create(AExpression: TExpression);
    property Expression: TExpression read FExpression;
  end;

  { how to assign to it, by what is on the left }
  TAssignType = (NON_PROPERTY, NAMED_PROPERTY, KEYED_PROPERTY, NAMED_SUPER_PROPERTY, KEYED_SUPER_PROPERTY,
    PRIVATE_METHOD, PRIVATE_GETTER_ONLY, PRIVATE_SETTER_ONLY, PRIVATE_GETTER_AND_SETTER, PRIVATE_DEBUG_DYNAMIC);

  { a.b and a[b] }
  TProperty = class(TExpression)
  private
    FObj, FKey: TExpression;
    FIsOptionalChainLink: Boolean;
  public
    constructor Create(AObj, AKey: TExpression; APosition: LongInt; AIsOptionalChainLink: Boolean = False);
    function IsSuperAccess: Boolean;
    function IsPrivateReference: Boolean;
    { nil is no property }
    class function GetAssignType(AProperty: TProperty): TAssignType; static;
    property Obj: TExpression read FObj;
    property Key: TExpression read FKey;
    property IsOptionalChainLink: Boolean read FIsOptionalChainLink;
  end;

  { where ... is in the arguments }
  TSpreadPosition = (kNoSpread, kHasFinalSpread, kHasNonFinalSpread);

  { calls with and without new }
  TCallBase = class(TExpression)
  private
    FExpression: TExpression;
    FSpreadPosition: TSpreadPosition;
  public
    Arguments: TExpressionList;
    constructor Create(ANodeType: TNodeType; AExpression: TExpression; const AArguments: TExpressionList;
      APosition: LongInt; HasSpread: Boolean);
    property Expression: TExpression read FExpression;
    property SpreadPosition: TSpreadPosition read FSpreadPosition;
  end;

  { what is called decides what this is, and which instruction can be used }
  TCallType = (GLOBAL_CALL, WITH_CALL, NAMED_PROPERTY_CALL, KEYED_PROPERTY_CALL, NAMED_OPTIONAL_CHAIN_PROPERTY_CALL,
    KEYED_OPTIONAL_CHAIN_PROPERTY_CALL, NAMED_SUPER_PROPERTY_CALL, KEYED_SUPER_PROPERTY_CALL, PRIVATE_CALL,
    PRIVATE_OPTIONAL_CHAIN_CALL, SUPER_CALL, OTHER_CALL);

  TCall = class(TCallBase)
  private
    FEvalScopeInfoIndex: LongInt;
    FIsTaggedTemplate, FIsOptionalChainLink: Boolean;
  public
    constructor Create(AExpression: TExpression; const AArguments: TExpressionList; APosition: LongInt;
      HasSpread: Boolean; AEvalScopeInfoIndex: LongInt = 0; AIsOptionalChainLink: Boolean = False);
    constructor CreateTaggedTemplate(AExpression: TExpression; const AArguments: TExpressionList;
      APosition: LongInt);
    function GetCallType: TCallType;
    function IsPossiblyEval: Boolean; inline;
    { above 0 for eval(...) }
    property EvalScopeInfoIndex: LongInt read FEvalScopeInfoIndex write FEvalScopeInfoIndex;
    property IsTaggedTemplate: Boolean read FIsTaggedTemplate;
    property IsOptionalChainLink: Boolean read FIsOptionalChainLink;
  end;

  { new a(b) }
  TCallNew = class(TCallBase)
  public
    constructor Create(AExpression: TExpression; const AArguments: TExpressionList; APosition: LongInt;
      HasSpread: Boolean);
  end;

  TSuperCallReference = class;

  { super(...args) in a constructor that nobody wrote }
  TSuperCallForwardArgs = class(TExpression)
  private
    FExpression: TSuperCallReference;
  public
    constructor Create(AExpression: TSuperCallReference; APosition: LongInt);
    property Expression: TSuperCallReference read FExpression;
  end;

  { a function of V8 itself, which only the parser or a test can ask for }
  TCallRuntime = class(TExpression)
  private
    FFunctionId: TRuntimeFunctionId;
  public
    Arguments: TExpressionList;
    constructor Create(AFunctionId: TRuntimeFunctionId; const AArguments: TExpressionList; APosition: LongInt);
    property FunctionId: TRuntimeFunctionId read FFunctionId;
  end;

  { -a, !a, typeof a and others }
  TUnaryOperation = class(TExpression)
  private
    FOp: TToken;
    FExpression: TExpression;
  public
    constructor Create(AOp: TToken; AExpression: TExpression; APosition: LongInt);
    property Op: TToken read FOp;
    property Expression: TExpression read FExpression;
  end;

  { a + b }
  TBinaryOperation = class(TExpression)
  private
    FOp: TToken;
    FLeft, FRight: TExpression;
  public
    constructor Create(AOp: TToken; ALeft, ARight: TExpression; APosition: LongInt);
    { is one side a small number? }
    function IsSmiLiteralOperation(out Other: TExpression; out Value: LongInt): Boolean;
    property Op: TToken read FOp;
    property Left: TExpression read FLeft;
    property Right: TExpression read FRight write FRight;
  end;

  { one more + b }
  TNaryOperationEntry = record
    Expression: TExpression;
    OpPosition: LongInt;
  end;

  { several of the same kind: First + Subsequent[0] + Subsequent[1]... }
  TNaryOperation = class(TExpression)
  private
    FOp: TToken;
    FFirst: TExpression;
  public
    Subsequent: TZoneList<TNaryOperationEntry>;
    constructor Create(AOp: TToken; AFirst: TExpression);
    procedure AddSubsequent(Expression: TExpression; OpPosition: LongInt);
    property Op: TToken read FOp;
    property First: TExpression read FFirst;
  end;

  { ++ and -- }
  TCountOperation = class(TExpression)
  private
    FOp: TToken;
    FIsPrefix: Boolean;
    FExpression: TExpression;
  public
    constructor Create(AOp: TToken; AIsPrefix: Boolean; AExpression: TExpression; APosition: LongInt);
    property Op: TToken read FOp;
    property IsPrefix: Boolean read FIsPrefix;
    property Expression: TExpression read FExpression;
  end;

  { a < b, a === b, a in b and others }
  TCompareOperation = class(TExpression)
  private
    FOp: TToken;
    FLeft, FRight: TExpression;
  public
    constructor Create(AOp: TToken; ALeft, ARight: TExpression; APosition: LongInt);
    { these are about one side or the other }
    function IsLiteralStrictCompareBoolean(out Other: TExpression; out Literal: TLiteral): Boolean;
    function IsLiteralCompareUndefined(out Other: TExpression): Boolean;
    function IsLiteralCompareNull(out Other: TExpression): Boolean;
    function IsLiteralCompareEqualVariable(out Other: TExpression; out Literal: TLiteral): Boolean;
    property Op: TToken read FOp;
    property Left: TExpression read FLeft;
    property Right: TExpression read FRight;
  end;

  { ...a }
  TSpread = class(TExpression)
  private
    FExpression: TExpression;
    FExpressionPosition: LongInt;
  public
    constructor Create(AExpression: TExpression; APosition, AExpressionPosition: LongInt);
    property Expression: TExpression read FExpression;
    property ExpressionPosition: LongInt read FExpressionPosition;
  end;

  { one condition ? value }
  TConditionalChainEntry = record
    Condition, ThenExpression: TExpression;
    ConditionPosition: LongInt;
  end;

  { a ? b : c ? d : e }
  TConditionalChain = class(TExpression)
  private
    FElseExpression: TExpression;
  public
    Entries: TZoneList<TConditionalChainEntry>;
    constructor Create(APosition: LongInt);
    procedure AddChainEntry(Condition, ThenExpression: TExpression; ConditionPosition: LongInt);
    property ElseExpression: TExpression read FElseExpression write FElseExpression;
  end;

  { a ? b : c }
  TConditional = class(TExpression)
  private
    FCondition, FThenExpression, FElseExpression: TExpression;
  public
    constructor Create(ACondition, AThenExpression, AElseExpression: TExpression; APosition: LongInt);
    property Condition: TExpression read FCondition;
    property ThenExpression: TExpression read FThenExpression;
    property ElseExpression: TExpression read FElseExpression;
  end;

  { a = b }
  TAssignment = class(TExpression)
  private
    FOp: TToken;
    FTarget, FValue: TExpression;
    { is it a function in a block that sets the var around it? }
    FLookupHoistingMode: TLookupHoistingMode;
  public
    constructor Create(ANodeType: TNodeType; AOp: TToken; ATarget, AValue: TExpression; APosition: LongInt);
    property Op: TToken read FOp;
    property Target: TExpression read FTarget;
    property Value: TExpression read FValue;
    property LookupHoistingMode: TLookupHoistingMode read FLookupHoistingMode write FLookupHoistingMode;
  end;

  { a += b }
  TCompoundAssignment = class(TAssignment)
  private
    FBinaryOperation: TBinaryOperation;
  public
    constructor Create(AOp: TToken; ATarget, AValue: TExpression; APosition: LongInt;
      ABinaryOperation: TBinaryOperation);
    property BinaryOperation: TBinaryOperation read FBinaryOperation;
  end;

  { yield, yield* and await }
  TOnAbruptResume = (kOnExceptionThrow, kNoControl);

  TSuspend = class(TExpression)
  private
    FExpression: TExpression;
    FOnAbruptResume: TOnAbruptResume;
  public
    constructor Create(ANodeType: TNodeType; AExpression: TExpression; APosition: LongInt;
      AOnAbruptResume: TOnAbruptResume);
    property Expression: TExpression read FExpression;
    property OnAbruptResume: TOnAbruptResume read FOnAbruptResume;
  end;

  { throw is an expression, so that the parser can put it anywhere }
  TThrow = class(TExpression)
  private
    FException: TExpression;
  public
    constructor Create(AException: TExpression; APosition: LongInt);
    property Exception: TExpression read FException;
  end;

  { a function in the script, or the script itself }
  TFunctionLiteral = class(TExpression)
  private
    FScope: TDeclarationScope;
    FRawName, FInferredName: TAstConsString;
    { what the parser has counted, to set aside enough room }
    FExpectedPropertyCount, FParameterCount, FFunctionLength, FFunctionTokenPosition, FSuspendCount: LongInt;
    { its number within the script, by which it is found again }
    FFunctionLiteralId: LongInt;
    FSyntaxKind: TFunctionSyntaxKind;
    FPretenure, FHasDuplicateParameters, FRequiresInstanceMembersInitializer: Boolean;
    FHasStaticPrivateMethodsOrAccessors, FHasBraces: Boolean;
    procedure SetInferredName(Value: TAstConsString);
  public
    Body: TStatementList;
    constructor Create(AName: TAstConsString; Factory: TAstValueFactory; AScope: TDeclarationScope;
      const ABody: TStatementList; AExpectedPropertyCount, AParameterCount, AFunctionLength: LongInt;
      ASyntaxKind: TFunctionSyntaxKind; AHasDuplicateParameters, IsEager: Boolean; APosition: LongInt;
      AHasBraces: Boolean; AFunctionLiteralId: LongInt);
    function HasSharedName: Boolean; inline;
    function IsAnonymousExpression: Boolean; inline;
    function IsToplevel: Boolean; inline;
    function StartPosition: LongInt;
    function EndPosition: LongInt;
    function ReturnPosition: LongInt;
    function LanguageMode: TLanguageMode;
    function Kind: TFunctionKind;
    function CanSuspend: Boolean;
    function AllowsLazyCompilation: Boolean;
    { it is likely to be called at once, or must be there }
    function ShouldEagerCompile: Boolean;
    procedure SetShouldEagerCompile;
    procedure AddExpectedProperties(Count: LongInt);
    { its name, or else the one that it was given to }
    function DebugName: UnicodeString;
    property Scope: TDeclarationScope read FScope;
    { nil if it gets one when it is made }
    property RawName: TAstConsString read FRawName write FRawName;
    property InferredName: TAstConsString read FInferredName write SetInferredName;
    property ExpectedPropertyCount: LongInt read FExpectedPropertyCount;
    property ParameterCount: LongInt read FParameterCount;
    { what .length says }
    property FunctionLength: LongInt read FFunctionLength;
    property FunctionTokenPosition: LongInt read FFunctionTokenPosition write FFunctionTokenPosition;
    property SuspendCount: LongInt read FSuspendCount write FSuspendCount;
    property FunctionLiteralId: LongInt read FFunctionLiteralId write FFunctionLiteralId;
    property SyntaxKind: TFunctionSyntaxKind read FSyntaxKind;
    property Pretenure: Boolean read FPretenure write FPretenure;
    property HasDuplicateParameters: Boolean read FHasDuplicateParameters;
    property RequiresInstanceMembersInitializer: Boolean read FRequiresInstanceMembersInitializer
      write FRequiresInstanceMembersInitializer;
    property HasStaticPrivateMethodsOrAccessors: Boolean read FHasStaticPrivateMethodsOrAccessors
      write FHasStaticPrivateMethodsOrAccessors;
  end;

  { what a class can have }
  TClassLiteralPropertyKind = (METHOD, GETTER, SETTER, FIELD);

  { a method, getter, setter or field }
  TClassLiteralProperty = class(TLiteralProperty)
  private
    FKind: TClassLiteralPropertyKind;
    FIsStatic, FIsPrivate: Boolean;
    FPrivateOrComputedNameProxy: TVariableProxy;
  public
    constructor Create(AKey, AValue: TExpression; AKind: TClassLiteralPropertyKind; AIsStatic, AIsComputedName,
      AIsPrivate: Boolean);
    procedure SetComputedNameProxy(Proxy: TVariableProxy);
    function ComputedNameVariable: TVariable; inline;
    procedure SetPrivateNameProxy(Proxy: TVariableProxy);
    function PrivateNameVariable: TVariable; inline;
    property Kind: TClassLiteralPropertyKind read FKind;
    property IsStatic: Boolean read FIsStatic;
    property IsPrivate: Boolean read FIsPrivate;
  end;

  { members in the order of the script }
  TClassPropertyList = TZoneList<TClassLiteralProperty>;

  { one of the two is nil }
  TClassLiteralStaticElement = record
    ClassProperty: TClassLiteralProperty;
    StaticBlock: TBlock;
  end;

  TClassStaticElementList = TZoneList<TClassLiteralStaticElement>;

  { gives a new object its fields. It is the body of a function that the constructor calls }
  TInitializeClassMembersStatement = class(TStatement)
  public
    Fields: TClassPropertyList;
    constructor Create(const AFields: TClassPropertyList; APosition: LongInt);
  end;

  { runs once, when the class is made }
  TInitializeClassStaticElementsStatement = class(TStatement)
  public
    Elements: TClassStaticElementList;
    constructor Create(const AElements: TClassStaticElementList; APosition: LongInt);
  end;

  { class a extends b, with functions for what it does }
  TClassLiteral = class(TExpression)
  private
    FScope: TClassScope;
    FExtends: TExpression;
    FConstructor, FStaticInitializer, FInstanceMembersInitializer: TFunctionLiteral;
    FEndPosition: LongInt;
    FHasStaticComputedNames, FIsAnonymousExpression: Boolean;
    FHomeObject, FStaticHomeObject: TVariable;
  public
    { those with # are known by variables and not by names }
    PublicMembers, PrivateMembers: TClassPropertyList;
    constructor Create(AScope: TClassScope; AExtends: TExpression; AConstructor: TFunctionLiteral;
      const APublicMembers, APrivateMembers: TClassPropertyList; AStaticInitializer,
      AInstanceMembersInitializer: TFunctionLiteral; AStartPosition, AEndPosition: LongInt;
      AHasStaticComputedNames, AIsAnonymousExpression: Boolean; AHomeObject, AStaticHomeObject: TVariable);
    property Scope: TClassScope read FScope;
    property Extends: TExpression read FExtends;
    property ConstructorFunction: TFunctionLiteral read FConstructor;
    { nil if there is nothing for them to do }
    property StaticInitializer: TFunctionLiteral read FStaticInitializer;
    property InstanceMembersInitializerFunction: TFunctionLiteral read FInstanceMembersInitializer;
    property EndPosition: LongInt read FEndPosition;
    property HasStaticComputedNames: Boolean read FHasStaticComputedNames;
    property IsAnonymousExpression: Boolean read FIsAnonymousExpression;
    property HomeObject: TVariable read FHomeObject;
    property StaticHomeObject: TVariable read FStaticHomeObject;
  end;

  { super.a, where the object is found through that variable }
  TSuperPropertyReference = class(TExpression)
  private
    FHomeObject: TVariableProxy;
  public
    constructor Create(AHomeObject: TVariableProxy; APosition: LongInt);
    property HomeObject: TVariableProxy read FHomeObject;
  end;

  { super(), which needs to know the function and new.target }
  TSuperCallReference = class(TExpression)
  private
    FNewTargetVariable, FThisFunctionVariable: TVariableProxy;
  public
    constructor Create(ANewTargetVariable, AThisFunctionVariable: TVariableProxy; APosition: LongInt);
    property NewTargetVariable: TVariableProxy read FNewTargetVariable;
    property ThisFunctionVariable: TVariableProxy read FThisFunctionVariable;
  end;

  { import(...) }
  TImportCallExpression = class(TExpression)
  private
    FSpecifier, FImportOptions: TExpression;
    FPhase: TModuleImportPhase;
  public
    constructor Create(ASpecifier: TExpression; APhase: TModuleImportPhase; AImportOptions: TExpression;
      APosition: LongInt);
    property Specifier: TExpression read FSpecifier;
    property Phase: TModuleImportPhase read FPhase;
    { may be nil }
    property ImportOptions: TExpression read FImportOptions;
  end;

  { () before => }
  TEmptyParentheses = class(TExpression)
  public
    constructor Create(APosition: LongInt);
  end;

  { what a tag gets as its first argument }
  TGetTemplateObject = class(TExpression)
  public
    { nil for one with a wrong escape sequence }
    CookedStrings, RawStrings: TAstStringList;
    constructor Create(const ACookedStrings, ARawStrings: TAstStringList; APosition: LongInt);
  end;

  { `text` with values in it }
  TTemplateLiteral = class(TExpression)
  public
    { there is one more of them than of substitutions }
    StringParts: TAstStringList;
    Substitutions: TExpressionList;
    constructor Create(const AStringParts: TAstStringList; const ASubstitutions: TExpressionList;
      APosition: LongInt);
  end;

  { --- scopes --- }

  { what is found of a variable in an earlier compilation }
  TVariableLookupResult = record
    Mode: TVariableMode;
    InitializationFlag: TInitializationFlag;
    MaybeAssigned: TMaybeAssignedFlag;
    IsStatic: Boolean;
    InitializerPosition: LongInt;
  end;

  { what is left of a scope once its code is made }
  TScopeInfo = class(TZoneObject)
  public
    ScopeType: TScopeType;
    { HasContext is False only for an eval that needs none, but is there because of what var means in it }
    IsDeclarationScope, HasContext: Boolean;
    LanguageMode: TLanguageMode;
    FunctionKind: TFunctionKind;
    StartPosition, EndPosition: LongInt;
    SloppyEvalCanExtendVars, ClassScopeHasPrivateBrand, PrivateNameLookupSkipsOuterClass: Boolean;
    { of a block around an object literal, whose methods use super }
    HasHomeObject: Boolean;
    { it was the scope of a function that was made at the beginning of the one around it }
    IsHoistedInContext: Boolean;
    { of an eval: where it was called }
    EvalPosition: LongInt;
    { -1 if there is none }
    ReceiverContextSlotIndex: LongInt;
    { of a class whose static methods are used by functions within it. nil if it is not kept }
    SavedClassVariable: TAstRawString;
    SavedClassVariableIndex: LongInt;
    { of the scope of a catch }
    CatchVariable: TAstRawString;
    CatchVariableMaybeAssigned: TMaybeAssignedFlag;
    { the scope around it, or nil }
    Outer: TScopeInfo;
    { below 0 if there is none }
    function ContextSlotIndex(Name: TAstRawString; out Found: TVariableLookupResult): LongInt; virtual; abstract;
    { 0 if there is none }
    function ModuleIndex(Name: TAstRawString; out Found: TVariableLookupResult): LongInt; virtual; abstract;
    { of the name of the function within itself }
    function FunctionContextSlotIndex(Name: TAstRawString): LongInt; virtual; abstract;
  end;

  { is for the scopes within that scope asked for too? }
  TScopeIteration = (kContinue, kDescend);
  TScopeCallback = function(Scope: TScope): TScopeIteration;

  { the area of a script in which its variables can be seen }
  TScope = class(TZoneObject)
  protected
    { the scopes form a tree, in which each has the next one and its last child }
    FOuterScope, FInnerScope, FSibling: TScope;
    FScopeInfo: TScopeInfo;
    FScopeName: TAstRawString;
    { how many places it needs in registers and in its context }
    FStartPosition, FEndPosition, FStackSlotCount, FHeapSlotCount: LongInt;
    FScopeType: TScopeType;
    FLanguageMode: TLanguageMode;
    { what is known of eval in it, which could use or make any variable }
    FCallsEval, FSloppyEvalCanExtendVars, FIsNonlinear, FIsHidden, FIsDynamicScope, FInnerScopeCallsEval: Boolean;
    FHasForcedContextAllocationForParameters, FIsDeclarationScope, FPrivateNameLookupSkipsOuterClass: Boolean;
    FNeedsHomeObject, FIsBlockScopeForObjectLiteral, FHasUsingDeclaration, FHasAwaitUsingDeclaration: Boolean;
    FIsWrappedFunction, FIsHoistedInContext: Boolean;
    procedure SetDefaults;
    { what follows is for the parser and the analysis only }
    function Declare(Name: TAstRawString; Mode: TVariableMode; Kind: TVariableKind;
      InitializationFlag: TInitializationFlag; MaybeAssigned: TMaybeAssignedFlag; out WasAdded: Boolean): TVariable;
    function NonLocal(Name: TAstRawString; Mode: TVariableMode): TVariable;
    function LookupInScopeInfo(Name: TAstRawString; Cache: TScope): TVariable;
    class function Lookup(IsDeserialized: Boolean; Proxy: TVariableProxy; Scope: TScope;
      var AccessPosition: LongInt; CacheScope: TScope; ForceContextAllocation: Boolean): TVariable; static;
    class function LookupOutside(Proxy: TVariableProxy; Scope: TScope; var AccessPosition: LongInt;
      CacheScope: TScope; ForceContextAllocation: Boolean): TVariable; static;
    class function LookupWith(Proxy: TVariableProxy; Scope: TScope; var AccessPosition: LongInt; CacheScope: TScope;
      ForceContextAllocation: Boolean): TVariable; static;
    class function LookupSloppyEval(Proxy: TVariableProxy; Scope: TScope; var AccessPosition: LongInt;
      CacheScope: TScope; ForceContextAllocation: Boolean): TVariable; static;
    function UpdateNeedsHoleCheck(Variable: TVariable; Proxy: TVariableProxy; AccessPosition: LongInt): Boolean;
    procedure UpdateVariableMaybeAssigned(Variable: TVariable; Proxy: TVariableProxy);
    procedure ResolveVariable(Proxy: TVariableProxy);
    procedure ResolveVariablesRecursively;
    procedure MarkMaybeAssignedIfEval(Variable: TVariable);
    function MustAllocate(Variable: TVariable): Boolean;
    function MustAllocateInContext(Variable: TVariable): Boolean;
    procedure AllocateStackSlot(Variable: TVariable);
    procedure AllocateHeapSlot(Variable: TVariable);
    procedure AllocateNonParameterLocal(Variable: TVariable);
    procedure AllocateNonParameterLocalsAndDeclaredGlobals;
    procedure AllocateVariablesRecursively;
    procedure RewriteReplGlobalVariables;
    procedure AddInnerScope(Inner: TScope);
    function NewTemporaryWith(Name: TAstRawString; MaybeAssigned: TMaybeAssignedFlag): TVariable;
  public
    { all of its own variables by their names. Those that the parser made are only in Locals, where all are in the
      order in which they get their places }
    Variables: TVariableMap;
    Locals: TZoneList<TVariable>;
    { names that were used in it and do not belong to a variable yet }
    UnresolvedList: TZoneList<TVariableProxy>;
    { let a, function a and so on, in the order of the script }
    Declarations: TZoneList<TDeclaration>;
    { the outermost one, if AOuterScope is nil }
    constructor Create(AOuterScope: TScope; AScopeType: TScopeType);
    constructor CreateFrom(Info: TScopeInfo; AScopeType: TScopeType);
    { all scopes around what is compiled now, within ScriptScope. Returns the innermost }
    class function DeserializeScopeChain(Info: TScopeInfo; ScriptScope: TDeclarationScope;
      Factory: TAstValueFactory): TScope; static;

    function AsDeclarationScope: TDeclarationScope; inline;
    function AsModuleScope: TModuleScope; inline;
    function AsClassScope: TClassScope; inline;
    function UniqueIdInScript: LongInt;
    function IsFromScopeInfo: Boolean; inline;
    procedure MarkUnresolvedVariablesAsInsideTryCatch;
    { takes a block without variables out, and returns nil then }
    function FinalizeBlockScope: TScope;

    function LookupLocal(Name: TAstRawString): TVariable; inline;
    function LookupInScopeOrScopeInfo(Name: TAstRawString; Cache: TScope): TVariable;
    function DeclareVariable(Declaration: TDeclaration; Name: TAstRawString; Mode: TVariableMode;
      Kind: TVariableKind; Init: TInitializationFlag; out WasAdded, IsRedefinition: Boolean;
      var IsAllowed: Boolean): TVariable;
    { nil if there is another that does not allow it }
    function DeclareVariableName(Name: TAstRawString; Mode: TVariableMode; out WasAdded: Boolean;
      Kind: TVariableKind = TVariableKind.NORMAL_VARIABLE): TVariable;
    function DeclareCatchVariableName(Name: TAstRawString): TVariable;
    function DeclareHomeObjectVariable(Factory: TAstValueFactory): TVariable;
    function DeclareStaticHomeObjectVariable(Factory: TAstValueFactory): TVariable;
    function NewUnresolved(Name: TAstRawString; Position: LongInt): TVariableProxy;
    procedure AddUnresolved(Proxy: TVariableProxy); inline;
    { it was no use of a variable, but a label or the parameter of an arrow function }
    procedure DeleteUnresolved(Proxy: TVariableProxy); inline;
    { one that no script can name }
    function NewTemporary(Name: TAstRawString): TVariable;
    { the first name of Scope that is also declared here, with a mode up to Limit }
    function FindVariableDeclaredIn(Scope: TScope; Limit: TVariableMode): TAstRawString;
    procedure ForceDynamicLookup(Proxy: TVariableProxy);

    procedure RecordEvalCall;
    procedure RecordInnerScopeEvalCall;
    procedure ForceContextAllocationForParameters;

    function IsEvalScope: Boolean; inline;
    function IsFunctionScope: Boolean; inline;
    function IsModuleScope: Boolean; inline;
    function IsScriptScope: Boolean; inline;
    function IsCatchScope: Boolean; inline;
    { also one of a class }
    function IsBlockScope: Boolean; inline;
    function IsWithScope: Boolean; inline;
    function IsClosureScope: Boolean; inline;
    function IsClassScope: Boolean; inline;
    function IsReplModeScope: Boolean; inline;
    function IsHomeObjectScope: Boolean;
    function IsConstructorScope: Boolean;
    function ForceContextForLanguageMode: Boolean;
    { has it something that functions within it keep, or that eval or with finds? Known once it is analysed }
    function NeedsContext: Boolean; inline;
    function NeedsScopeInfo: Boolean;
    function HasSimpleParameters: Boolean;
    function ShouldBanArguments: Boolean;
    function HasContextExtensionSlot: Boolean;
    function ContextHeaderLength: LongInt;
    function ContextLocalCount: LongInt;
    procedure ForEach(Callback: TScopeCallback);
    function IsOuterScopeOf(Other: TScope): Boolean;
    function IsOuterScopeUpToClosureScopeOf(Other: TScope): Boolean;
    { how many contexts there are up to Scope }
    function ContextChainLength(Scope: TScope): LongInt;
    function ContextChainLengthUntilOutermostSloppyEval: LongInt;
    { where a var goes }
    function GetDeclarationScope: TDeclarationScope;
    function GetNonEvalDeclarationScope: TDeclarationScope;
    { the one of the function }
    function GetClosureScope: TDeclarationScope;
    { where this belongs to }
    function GetReceiverScope: TDeclarationScope;
    { the class or object that super is about, or nil }
    function GetHomeObjectScope: TScope;
    function GetConstructorScope: TDeclarationScope;
    function GetScriptScope: TDeclarationScope;
    function GetOuterScopeWithContext: TScope;
    function ClosureFunctionKind: TFunctionKind;
    function CatchVariable: TVariable;
    function HasThisReference: Boolean;
    procedure RemoveInnerScope(Inner: TScope);

    property ScopeType: TScopeType read FScopeType;
    property OuterScope: TScope read FOuterScope;
    { the last one that was made. Sibling is the one before it }
    property InnerScope: TScope read FInnerScope;
    property Sibling: TScope read FSibling;
    property ScopeInfo: TScopeInfo read FScopeInfo;
    { only for printing it }
    property ScopeName: TAstRawString read FScopeName write FScopeName;
    property StartPosition: LongInt read FStartPosition write FStartPosition;
    property EndPosition: LongInt read FEndPosition write FEndPosition;
    property StackSlotCount: LongInt read FStackSlotCount;
    property HeapSlotCount: LongInt read FHeapSlotCount;
    property LanguageMode: TLanguageMode read FLanguageMode write FLanguageMode;
    property IsDeclarationScope: Boolean read FIsDeclarationScope;
    { a switch, where a let may be passed by }
    property IsNonlinear: Boolean read FIsNonlinear write FIsNonlinear;
    property IsHidden: Boolean read FIsHidden write FIsHidden;
    property CallsEval: Boolean read FCallsEval;
    { an eval can add variables to it }
    property SloppyEvalCanExtendVars: Boolean read FSloppyEvalCanExtendVars;
    property IsDynamicScope: Boolean read FIsDynamicScope;
    property InnerScopeCallsEval: Boolean read FInnerScopeCallsEval;
    property HasForcedContextAllocationForParameters: Boolean read FHasForcedContextAllocationForParameters;
    { it is behind extends, where the names with # of the class are not there }
    property PrivateNameLookupSkipsOuterClass: Boolean read FPrivateNameLookupSkipsOuterClass;
    property NeedsHomeObject: Boolean read FNeedsHomeObject write FNeedsHomeObject;
    property IsBlockScopeForObjectLiteral: Boolean read FIsBlockScopeForObjectLiteral
      write FIsBlockScopeForObjectLiteral;
    property IsWrappedFunction: Boolean read FIsWrappedFunction write FIsWrappedFunction;
    property HasUsingDeclaration: Boolean read FHasUsingDeclaration;
    property HasAwaitUsingDeclaration: Boolean read FHasAwaitUsingDeclaration;
    property IsHoistedInContext: Boolean read FIsHoistedInContext write FIsHoistedInContext;
  end;

  { of a script, module, eval or function, and of blocks that are to have their own var }
  TDeclarationScope = class(TScope)
  private
    FFunctionKind: TFunctionKind;
    FParameterCount, FEvalPosition: LongInt;
    FSloppyBlockFunctions: TZoneList<TSloppyBlockFunctionStatement>;
    { variables that no script declares, as they are there by themselves }
    FReceiver, FFunctionVariable, FNewTarget, FArguments, FThisFunction, FGeneratorObject: TVariable;
    FHasSimpleParameters, FForceEagerCompilation, FHasRest, FHasArgumentsParameter, FUsesSuperProperty: Boolean;
    FShouldEagerCompile, FHasInferredFunctionName, FHasThisReference, FHasThisDeclaration: Boolean;
    FNeedsPrivateNameContextChainRecalc, FClassScopeHasPrivateBrand: Boolean;
    procedure SetDeclarationDefaults;
    procedure RecordDeclarationScopeEvalCall;
    procedure AllocateParameterLocals;
    procedure AllocateParameter(Variable: TVariable; Index: LongInt);
    procedure AllocateReceiver;
    procedure AllocateLocals;
  public
    Parameters: TZoneList<TVariable>;
    constructor Create(AOuterScope: TScope; AScopeType: TScopeType;
      AFunctionKind: TFunctionKind = TFunctionKind.kNormalFunction);
    constructor CreateFrom(Info: TScopeInfo; AScopeType: TScopeType);
    constructor CreateScriptScope(Factory: TAstValueFactory; Mode: TREPLMode = TREPLMode.kNo);
    { once all is parsed: which variables are meant, and where are they? False if there is no such private name }
    function Analyze(Errors: TPendingCompilationErrorHandler): Boolean;
    procedure DeserializeReceiver(Factory: TAstValueFactory);
    procedure RecordSuperPropertyUsage;
    procedure DeclareThis(Factory: TAstValueFactory);
    procedure DeclareArguments(Factory: TAstValueFactory);
    procedure DeclareDefaultFunctionVariables(Factory: TAstValueFactory);
    { the name of the function within itself. After all others }
    function DeclareFunctionVar(Name: TAstRawString; Cache: TScope = nil): TVariable;
    function DeclareGeneratorObjectVar(Name: TAstRawString): TVariable;
    { of several with the same name the last one counts }
    function DeclareParameter(Name: TAstRawString; Mode: TVariableMode; IsRest: Boolean; Factory: TAstValueFactory;
      Position: LongInt): TVariable;
    function DeclareDynamicGlobal(Name: TAstRawString; Kind: TVariableKind; Cache: TScope): TVariable;
    procedure DeclareSloppyBlockFunction(Statement: TSloppyBlockFunctionStatement);
    procedure HoistSloppyBlockFunctions;
    { a var that a let is in the way of, or nil }
    function CheckConflictingVarDeclarations: TDeclaration;
    procedure MakeParametersNonSimple;
    procedure AddLocal(Variable: TVariable); inline;
    { a function in the arguments of an arrow function goes with them }
    procedure TakeUnresolvedReferencesFromParent;
    function IsArrowScope: Boolean; inline;
    function AllowsLazyCompilation: Boolean;
    function ShouldEagerCompile: Boolean; inline;
    procedure SetShouldEagerCompile; inline;
    procedure ForceEagerCompilation;
    function GetArgumentsType: TCreateArgumentsType;
    function RestParameter: TVariable;
    procedure UsesThis;
    procedure RecordNeedsPrivateNameContextChainRecalc;
    procedure RecalcPrivateNameContextChain;
    procedure SetModuleHasToplevelAwait;
    property FunctionKind: TFunctionKind read FFunctionKind;
    { without the one with ... }
    property ParameterCount: LongInt read FParameterCount;
    property EvalPosition: LongInt read FEvalPosition write FEvalPosition;
    property Receiver: TVariable read FReceiver;
    { those that nobody uses are nil once it is analysed }
    property FunctionVariable: TVariable read FFunctionVariable;
    property NewTargetVariable: TVariable read FNewTarget;
    property Arguments: TVariable read FArguments;
    property ThisFunctionVariable: TVariable read FThisFunction;
    property GeneratorObjectVariable: TVariable read FGeneratorObject;
    { no ..., no patterns, no values to begin with }
    property HasSimpleParameterList: Boolean read FHasSimpleParameters write FHasSimpleParameters;
    property HasRest: Boolean read FHasRest;
    property HasArgumentsParameter: Boolean read FHasArgumentsParameter;
    property UsesSuperProperty: Boolean read FUsesSuperProperty;
    property HasInferredFunctionName: Boolean read FHasInferredFunctionName write FHasInferredFunctionName;
    property HasOwnThisReference: Boolean read FHasThisReference write FHasThisReference;
    property HasThisDeclaration: Boolean read FHasThisDeclaration;
    property NeedsPrivateNameContextChainRecalc: Boolean read FNeedsPrivateNameContextChainRecalc;
    property ClassScopeHasPrivateBrand: Boolean read FClassScopeHasPrivateBrand write FClassScopeHasPrivateBrand;
  end;

  { a module also knows what comes in and goes out }
  TModuleScope = class(TDeclarationScope)
  private
    FModule: TSourceTextModuleDescriptor;
  public
    constructor Create(ScriptScope: TDeclarationScope; Factory: TAstValueFactory);
    constructor CreateFrom(Info: TScopeInfo);
    function UseVariable(Name: TAstRawString): Boolean;
    procedure AllocateModuleVariables;
    { nil if it is from an earlier compilation }
    property Module: TSourceTextModuleDescriptor read FModule;
  end;

  { a class has a second set of names, those with # }
  TClassScope = class(TScope)
  private
    { the brand, and the name of the class within itself }
    FBrand, FClassVariable: TVariable;
    FHasStaticPrivateMethods, FHasExplicitStaticPrivateMethodsAccess, FIsAnonymousClass: Boolean;
    FIsParsingHeritage: Boolean;
    function LookupPrivateName(Proxy: TVariableProxy): TVariable;
    function LookupPrivateNameInScopeInfo(Name: TAstRawString): TVariable;
  public
    PrivateNames: TVariableMap;
    UnresolvedPrivateNames: TZoneList<TVariableProxy>;
    constructor Create(AOuterScope: TScope; IsAnonymous: Boolean);
    constructor CreateFrom(Info: TScopeInfo; Factory: TAstValueFactory);
    function DeclarePrivateName(Name: TAstRawString; Mode: TVariableMode; IsStatic: Boolean;
      out WasAdded: Boolean): TVariable;
    function ResolvePrivateNames(Errors: TPendingCompilationErrorHandler): Boolean;
    { once the class is parsed. Returns one that certainly is not there, or nil }
    function ResolvePrivateNamesPartially: TVariableProxy;
    { by it methods with # know whether an object is of this class }
    function DeclareBrandVariable(Factory: TAstValueFactory; IsStatic: Boolean; Position: LongInt): TVariable;
    function DeclareClassVariable(Factory: TAstValueFactory; Name: TAstRawString; Position: LongInt): TVariable;
    function ShouldSaveClassVariable: Boolean;
    property Brand: TVariable read FBrand;
    property ClassVariable: TVariable read FClassVariable;
    { now comes what is behind extends }
    property IsParsingHeritage: Boolean read FIsParsingHeritage write FIsParsingHeritage;
    property HasStaticPrivateMethods: Boolean read FHasStaticPrivateMethods;
    property IsAnonymousClass: Boolean read FIsAnonymousClass;
  end;

  { goes through the classes around a scope, whose names with # can be used there }
  TPrivateNameScopeIterator = record
  private
    FStart, FCurrent: TScope;
    FSkippedAnyScopes: Boolean;
  public
    procedure Start(Scope: TScope);
    procedure Next;
    function Done: Boolean; inline;
    function Scope: TClassScope; inline;
    procedure AddUnresolvedPrivateName(Proxy: TVariableProxy);
  end;

  { how a scope was before something was parsed that may turn out to be the parameters of an arrow function. They must
    go into its scope then }
  TScopeSnapshot = record
  private
    FOuterScope, FDeclarationScope, FTopInnerScope: TScope;
    FTopUnresolved, FTopLocal: LongInt;
    FCallsEval, FSloppyEvalCanExtendVars: Boolean;
  public
    procedure Start(Scope: TScope);
    procedure Reparent(NewParent: TDeclarationScope);
    procedure MarkUnresolvedVariablesAsInsideTryCatch;
    { in any case, at the end }
    procedure Finish;
  end;

  { --- the factory --- }

  { makes the nodes for which more is to be done than to call the constructor }
  TAstNodeFactory = class
  private
    FEmptyStatement: TStatement;
    FThisExpression: TThisExpression;
    FFailureExpression: TExpression;
  public
    constructor Create;
    function ThisExpression: TThisExpression;
    { a Smi if it is one }
    function NewNumberLiteral(Number: Double; Position: LongInt): TLiteral;
    function NewUndefinedLiteral(Position: LongInt): TLiteral;
    function NewAssignment(Op: TToken; Target, Value: TExpression; Position: LongInt): TAssignment;
    { undefined if Expression is nil }
    function NewYield(Expression: TExpression; Position: LongInt; OnAbruptResume: TOnAbruptResume): TSuspend;
    function NewYieldStar(Expression: TExpression; Position: LongInt): TSuspend;
    function NewAwait(Expression: TExpression; Position: LongInt): TSuspend;
    property EmptyStatement: TStatement read FEmptyStatement;
    property FailureExpression: TExpression read FFailureExpression;
  end;

function DefaultInitializationFlag(Mode: TVariableMode): TInitializationFlag; inline;

implementation

{$I v8.ast.inc}
{$I v8.scopes.inc}

end.
