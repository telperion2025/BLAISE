{ v8.parser - makes the syntax tree of a script. After Chromium 150's v8/src/parsing/parser-base.h, parser.*,
  expression-scope.h and parse-info.*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here:
  - There is one class, as there is no preparser: the original only checks functions that are not called at once, and
    parses them when they are. Here they are parsed at once, and again when they are called for the first time.
  - What the original does by destructors at the end of a block stands there in words: Enter... and Leave.... Where a
    function ends early because of an error they may be missing if nothing that comes needs them.
  - What is only for asm.js, extensions, the debugger, coverage, statistics, hints on what to compile, and for what is
    switched off - accessor, import.source and import.defer - is not there.
  - Regular expressions are not looked at yet, only their flags. }
unit v8.parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses
  v8.ast, v8.ast_value_factory, v8.func_name_inferrer, v8.globals, v8.message_template, v8.modules,
  v8.pending_compilation_error_handler, v8.regexp_flags, v8.runtime, v8.scanner, v8.token, v8.zone;

type
  { what is to be parsed, and what is found }
  TParseInfo = class
  public
    { All that is made is in this zone, and lives as long }
    Zone: TZone;
    Factory: TAstValueFactory;
    NodeFactory: TAstNodeFactory;
    Errors: TPendingCompilationErrorHandler;
    { --- what is asked for --- }
    IsModule, IsEval, IsReplMode: Boolean;
    { %Name(...) is allowed }
    AllowNativesSyntax: Boolean;
    { all functions are compiled at once }
    IsEager: Boolean;
    { the text must be one function, and nothing else }
    OnlySingleFunctionLiteral: Boolean;
    LanguageMode: TLanguageMode;
    { of new Function(...), whose parameters end there. Otherwise -1 }
    ParametersEndPosition: LongInt;
    { the script is the body of a function with these }
    IsWrappedAsFunction: Boolean;
    WrappedArguments: array of UnicodeString;
    { the scope around an eval or a function, or nil }
    OuterScopeInfo: TScopeInfo;
    EvalFromPosition: LongInt;
    { these are of a function that is compiled later }
    IsReparse, IsHoistedInContext: Boolean;
    FunctionKind: TFunctionKind;
    FunctionSyntaxKind: TFunctionSyntaxKind;
    RequiresInstanceMembersInitializer, ClassScopeHasPrivateBrand, HasStaticPrivateMethodsOrAccessors: Boolean;
    PrivateNameLookupSkipsOuterClass: Boolean;
    { the stack may not go below this address. 0 is no limit }
    StackLimit: PtrUInt;
    { --- what is found --- }
    { nil if there is an error }
    Literal: TFunctionLiteral;
    ScriptScope: TDeclarationScope;
    MaxInfoId: LongInt;
    AllowEvalCache: Boolean;
    SourceUrl, SourceMappingUrl: UnicodeString;
    constructor Create;
    destructor Destroy; override;
  end;

  TParser = class;

  { --- variables of an expression --- }

  { (a, b) may be an expression or the parameters of an arrow function, and [a] an array or a pattern. So errors that
    there would be in the one or in the other are kept until it is known. After ExpressionScope and the classes that
    come from it. The order matters }
  TExpressionScopeKind = (kExpression, kMaybeArrowParameterDeclaration, kMaybeAsyncArrowParameterDeclaration,
    kParameterDeclaration, kVarDeclaration, kLexicalDeclaration);
  TExpressionErrorKind = (kExpression, kPattern);

  { a name in an expression that may become a parameter, and where its value ends }
  TTrackedVariable = record
    Proxy: TVariableProxy;
    InitializerPosition: LongInt;
  end;

  TPossibleError = record
    Location: TScriptLocation;
    Message: TMessageTemplate;
    procedure Clear; inline;
    { the first one stays }
    procedure Keep(const ALocation: TScriptLocation; AMessage: TMessageTemplate); inline;
  end;

  PExpressionScope = ^TExpressionScope;
  TExpressionScope = record
  private
    Parser: TParser;
    Parent: PExpressionScope;
    Kind: TExpressionScopeKind;
    HasPossibleParameterInChain, HasPossibleArrowParameterInChain, HasAsyncArrowInChain: Boolean;
    { of an arrow function }
    HasSimpleParameterList, UsesThis: Boolean;
    Mode: TVariableMode;
    { its variables, in FTrackedVariables of the parser }
    First, Stop: LongInt;
    FunctionLiteralId: LongInt;
    Errors: array[TExpressionErrorKind] of TPossibleError;
    { of an arrow function: why it can be none. Of parameters: a name that is there twice }
    DeclarationError: TPossibleError;
    { of var, let and const: where they go, and a list of their names, or nil }
    Scope: TScope;
    Names: PAstStringList;
    procedure Enter(AParser: TParser; AKind: TExpressionScopeKind);
    procedure Leave;
    procedure Report(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure Validate(Which: TExpressionErrorKind);
  public
    procedure EnterExpression(AParser: TParser);
    procedure EnterArrowHead(AParser: TParser; AFunctionKind: TFunctionKind; AFunctionLiteralId: LongInt);
    procedure EnterParameters(AParser: TParser);
    procedure EnterVariables(AParser: TParser; AMode: TVariableMode; ANames: PAstStringList);

    { what can still come of it }
    function CanBeExpression: Boolean; inline;
    function CanBeDeclaration: Boolean; inline;
    function CanBeParameterDeclaration: Boolean; inline;
    function IsCertainlyDeclaration: Boolean; inline;
    function IsArrowHead: Boolean; inline;
    { a use of a variable, or a declaration of it, as may be }
    function NewVariable(Name: TAstRawString; Position: LongInt): TVariableProxy;
    function Declare(Name: TAstRawString; Position: LongInt): TVariable;
    procedure MarkIdentifierAsAssigned;
    procedure ValidateAsPattern(Expression: TExpression; Start, AStop: LongInt);
    procedure ValidateAsExpression;
    procedure RecordAsyncArrowParametersError(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure RecordParameterInitializerError(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure RecordThisUse;
    procedure RecordPatternError(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure RecordStrictModeParameterError(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure RecordDeclarationError(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure RecordExpressionError(const Location: TScriptLocation; Message: TMessageTemplate);
    procedure RecordNonSimpleParameter;
    { variables from Index on have their first values at Position. Returns the index for the next time }
    function SetInitializers(Index, Position: LongInt): LongInt;

    { one of these ends an expression, before Leave }
    procedure ValidateExpression;
    procedure ValidatePattern(Expression: TExpression; Start, AStop: LongInt);
    function ValidateAndRewriteReference(Expression: TExpression; Start, AStop: LongInt): TExpression;
    { it was no arrow function: the variables belong to the expression around it }
    procedure ValidateNoArrowHead;
    function ValidateAndCreateScope: TDeclarationScope;
  end;

  { Collects the errors of several expressions one after the other, as each may forget those that it has itself. After
    AccumulationScope }
  TAccumulationScope = record
  private
    Scope: PExpressionScope;
    Errors: array[TExpressionErrorKind] of TPossibleError;
  public
    procedure Enter(AScope: PExpressionScope);
    procedure Accumulate;
    procedure ValidateExpression;
    procedure Leave;
  end;
  PAccumulationScope = ^TAccumulationScope;

  { --- parts of the parser's state --- }

  TFormalParameter = class(TZoneObject)
  { one of a function: name, pattern, default value }
  public
    Pattern, Initializer: TExpression;
    Position, InitializerEndPosition: LongInt;
    IsRest: Boolean;
    function Name: TAstRawString; inline;
  end;

  { all of a function }
  TFormalParameters = class(TZoneObject)
  public
    Scope: TDeclarationScope;
    Params: TZoneList<TFormalParameter>;
    HasRest, IsSimple: Boolean;
    { length counts up to the first one with a default value }
    FunctionLength, Arity: LongInt;
    DuplicateLocation: TScriptLocation;
    { not allowed if the function turns out to be strict }
    StrictError: TPossibleError;
    constructor Create(AScope: TDeclarationScope);
    { without the one with ... }
    function Count: LongInt; inline;
    procedure UpdateArityAndFunctionLength(IsOptional, IsRest: Boolean);
    function HasDuplicate: Boolean; inline;
  end;

  { what break and continue can go to }
  PJumpTarget = ^TJumpTarget;
  TJumpTarget = record
    Previous: PJumpTarget;
    Statement: TBreakableStatement;
    Labels, OwnLabels: PAstStringList;
    { also without a label }
    IsForAnonymous: Boolean;
  end;

  PFunctionState = ^TFunctionState;
  TFunctionState = record
    Outer: PFunctionState;
    OuterScope: TScope;
    Scope: TDeclarationScope;
    Targets: PJumpTarget;
    ExpectedPropertyCount, SuspendCount, LoopNestingDepth: LongInt;
    NextFunctionIsLikelyCalled, PreviousFunctionWasLikelyCalled, ContainsFunctionOrEval: Boolean;
    OuterHasGeneratorInChain: Boolean;
    function Kind: TFunctionKind; inline;
  end;

  { one of let a = 1, b = 2 }
  TDeclarationPair = record
    Pattern, Initializer: TExpression;
    ValuePosition: LongInt;
  end;

  { let a = 1, b = 2 }
  TDeclarationParsingResult = record
    Mode: TVariableMode;
    DeclarationPosition: LongInt;
    Declarations: TZoneList<TDeclarationPair>;
    FirstInitializerLocation, BindingsLocation: TScriptLocation;
  end;

  { what is in the brackets of catch (e) }
  TCatchInfo = record
    Pattern: TExpression;
    Variable: TVariable;
    Scope: TScope;
  end;

  { what is in the brackets of for (...) }
  TForInfo = record
    BoundNames: TAstStringList;
    Mode: TVisitMode;
    Position: LongInt;
    ParsingResult: TDeclarationParsingResult;
  end;

  { what is found out about a class while its members are read }
  TClassInfo = record
    Extends: TExpression;
    PublicMembers, PrivateMembers, InstanceFields: TClassPropertyList;
    { fields and blocks, in their order }
    StaticElements: TClassStaticElementList;
    ConstructorFunction: TFunctionLiteral;
    StaticElementsScope, InstanceMembersScope: TDeclarationScope;
    HomeObjectVariable, StaticHomeObjectVariable: TVariable;
    StaticElementsFunctionId, InstanceMembersFunctionId, ComputedFieldCount: LongInt;
    { the brand is the mark that objects get for private methods }
    HasSeenConstructor, HasStaticComputedNames, HasStaticPrivateMethodsOrAccessors, RequiresBrand: Boolean;
    IsAnonymous: Boolean;
  end;

  { what a property is only turns out after its name }
  TParsePropertyKind = (kAccessorGetter, kAccessorSetter, kValue, kShorthand, kAssign, kMethod, kClassField,
    kShorthandOrClassField, kSpread, kNotSet);
  TParseFunctionFlag = (kIsGenerator, kIsAsync);
  TParseFunctionFlags = set of TParseFunctionFlag;

  { one member of a class or an object, while it is read }
  TParsePropertyInfo = record
    AccumulationScope: PAccumulationScope;
    { nil if it has to be computed }
    Name: TAstRawString;
    FunctionFlags: TParseFunctionFlags;
    Kind: TParsePropertyKind;
    IsInClass, IsComputedName, IsPrivate, IsStatic, IsRest: Boolean;
    procedure Start(AIsInClass: Boolean; AAccumulationScope: PAccumulationScope);
    { from what comes after the name }
    function ParseKindFromToken(Token: TToken): Boolean;
  end;

  { what is known about the name of a function, so that it can be checked once the function is known to be strict }
  TFunctionNameValidity = (kFunctionNameIsStrictReserved, kSkipFunctionNameCheck, kFunctionNameValidityUnknown);
  TVariableDeclarationContext = (kStatementListItem, kStatement, kForStatement);

  { what is known of an arrow function before => comes }
  TNextArrowFunctionInfo = record
    StrictParameterError: TPossibleError;
    Scope: TDeclarationScope;
    FunctionLiteralId: LongInt;
    CouldBeImmediatelyInvoked: Boolean;
    procedure Reset;
  end;

  TExportClauseData = record
    ExportName, LocalName: TAstRawString;
    Location: TScriptLocation;
  end;

  TNamedImport = record
    ImportName, LocalName: TAstRawString;
    Location: TScriptLocation;
  end;

  TParser = class
  private
    FInfo: TParseInfo;
    FScanner: TScanner;
    FNames: TFuncNameInferrer;
    FStrings: TAstValueFactory;
    FNodes: TAstNodeFactory;
    FErrors: TPendingCompilationErrorHandler;
    FScope: TScope;
    { of an object literal: the one its methods are in if they use super }
    FObjectLiteralScope: TScope;
    { the one in which the parser began }
    FOriginalScope: TScope;
    FFunctionState: PFunctionState;
    FExpressionScope: PExpressionScope;
    FTrackedVariables: TZoneList<TTrackedVariable>;
    FParameters: TFormalParameters;
    FNextArrowFunction: TNextArrowFunctionInfo;
    FInfoId, FPositionAfterOpenParenthesis, FParametersEndPosition, FNamespaceExportCount: LongInt;
    FStackLimit: PtrUInt;
    FHasGeneratorInScopeChain, FHasModuleInScopeChain, FAcceptIn: Boolean;

    { --- small helpers --- }
    function Peek: TToken; inline;
    function PeekAhead: TToken; inline;
    function Next: TToken; inline;
    procedure Consume(Token: TToken); inline;
    function Check(Token: TToken): Boolean; inline;
    procedure Expect(Token: TToken); inline;
    procedure ExpectSemicolon;
    function PeekAnyIdentifier: Boolean; inline;
    function PeekContextualKeyword(Name: TAstRawString): Boolean; overload;
    function PeekContextualKeyword(Token: TToken): Boolean; overload;
    function CheckContextualKeyword(Name: TAstRawString): Boolean; overload;
    function CheckContextualKeyword(Token: TToken): Boolean; overload;
    procedure ExpectContextualKeyword(Name: TAstRawString; const FullName: UnicodeString = '';
      Position: LongInt = -1); overload;
    procedure ExpectContextualKeyword(Token: TToken); overload;
    function Position: LongInt; inline;
    function PeekPosition: LongInt; inline;
    function EndPosition: LongInt; inline;
    function PeekEndPosition: LongInt; inline;
    { from there to the end of the current token }
    function LocationFrom(Start: LongInt): TScriptLocation; inline;
    function HasError: Boolean; inline;
    procedure CheckStackOverflow; inline;
    procedure SetStackOverflow;
    function GetSymbol: TAstRawString; inline;
    function PeekNextInfoId: LongInt; inline;
    function GetNextInfoId: LongInt; inline;
    procedure ReportMessage(Message: TMessageTemplate; const Argument0: UnicodeString = '');
    procedure ReportMessageAt(const Location: TScriptLocation; Message: TMessageTemplate;
      const Argument0: UnicodeString = ''; const Argument1: UnicodeString = '');
    procedure ReportUnexpectedToken(Token: TToken);
    procedure ReportUnexpectedTokenAt(Location: TScriptLocation; Token: TToken);
    procedure CheckStrictOctalLiteral(Start, Stop: LongInt);
    function CheckTemplateEscapes(ShouldThrow: Boolean): Boolean;
    function ContainsLabel(Labels: PAstStringList; Name: TAstRawString): Boolean;
    procedure DeclareLabel(var Labels, OwnLabels: PAstStringList; Name: TAstRawString);
    procedure EnterTarget(out Target: TJumpTarget; Statement: TBreakableStatement; Labels, OwnLabels: PAstStringList;
      IsForAnonymous: Boolean);
    procedure LeaveTarget(const Target: TJumpTarget); inline;
    function LookupBreakTarget(Name: TAstRawString): TBreakableStatement;
    function LookupContinueTarget(Name: TAstRawString): TIterationStatement;
    procedure EnterFunction(out State: TFunctionState; Scope: TDeclarationScope);
    procedure LeaveFunction(const State: TFunctionState);

    { --- scopes and variables --- }
    function NewScope(ScopeType: TScopeType): TScope; inline;
    function NewVarBlockScope: TDeclarationScope; inline;
    function NewFunctionScope(Kind: TFunctionKind): TDeclarationScope;
    function LanguageMode: TLanguageMode; inline;
    function IsStrict: Boolean; inline;
    procedure RaiseLanguageMode(Mode: TLanguageMode);
    function IsGenerator: Boolean; inline;
    function IsAsync: Boolean; inline;
    function IsAwaitAllowed: Boolean; inline;
    function IsAwaitAsIdentifierDisallowed: Boolean; overload; inline;
    function IsAwaitAsIdentifierDisallowed(Kind: TFunctionKind): Boolean; overload; inline;
    function IsUsingAllowed: Boolean;
    function IsNextUsingKeyword(IsAwaitUsing: Boolean): Boolean;
    function IsNextLetKeyword: Boolean;
    function StartsWithUsingOrAwaitUsing: Boolean;
    procedure UseThis;
    function NewUnresolved(Name: TAstRawString; Position: LongInt): TVariableProxy;
    function NewTemporary(Name: TAstString): TVariable;
    function DeclareVariable(Name: TAstRawString; Kind: TVariableKind; Mode: TVariableMode; Init: TInitializationFlag;
      Scope: TScope; out WasAdded: Boolean; Start: LongInt; Stop: LongInt = kNoSourcePosition): TVariable;
    procedure Declare(Declaration: TDeclaration; Name: TAstRawString; Kind: TVariableKind; Mode: TVariableMode;
      Init: TInitializationFlag; Scope: TScope; out WasAdded: Boolean; Start: LongInt;
      Stop: LongInt = kNoSourcePosition);
    procedure DeclareUnboundVariable(Name: TAstRawString; Mode: TVariableMode; Init: TInitializationFlag;
      APosition: LongInt);
    function DeclareBoundVariable(Name: TAstRawString; Mode: TVariableMode; APosition: LongInt): TVariableProxy;
    procedure DeclareAndBindVariable(Proxy: TVariableProxy; Kind: TVariableKind; Mode: TVariableMode; Scope: TScope;
      out WasAdded: Boolean; InitializerPosition: LongInt; MarkUsed: Boolean);
    procedure CheckConflictingVarDeclarations(Scope: TDeclarationScope);
    procedure ReportVarRedeclarationIn(Name: TAstRawString; Scope: TScope);
    procedure InsertSloppyBlockFunctionVarBindings(Scope: TDeclarationScope);
    procedure PrepareGeneratorVariables;
    { from First on }
    procedure SetInitializerPositions(Scope: TScope; First, APosition: LongInt);

    { --- names --- }
    function IsEvalOrArguments(Name: TAstRawString): Boolean; inline;
    function IsArguments(Name: TAstRawString): Boolean; inline;
    function IsIdentifier(Expression: TExpression): Boolean; inline;
    function AsIdentifier(Expression: TExpression): TAstRawString; inline;
    function IsAssignableIdentifier(Expression: TExpression): Boolean;
    function IsValidReferenceExpression(Expression: TExpression): Boolean;
    function ClassifyPropertyIdentifier(Token: TToken; const Info: TParsePropertyInfo): Boolean;
    function ParseAndClassifyIdentifier(Token: TToken): TAstRawString;
    function ParseIdentifier(Kind: TFunctionKind): TAstRawString; overload;
    function ParseIdentifier: TAstRawString; overload;
    function ParseNonRestrictedIdentifier: TAstRawString;
    function ParsePropertyName: TAstRawString;
    function IsExtraordinaryPrivateNameAccessAllowed: Boolean;
    function ParsePropertyOrPrivatePropertyName: TExpression;
    procedure ClassifyParameter(Name: TAstRawString; Start, Stop: LongInt);
    procedure ClassifyArrowParameter(var Accumulation: TAccumulationScope; Start: LongInt; Parameter: TExpression);
    function IsStringLiteral(Statement: TStatement): Boolean;

    { --- expressions --- }
    function ExpressionFromIdentifier(Name: TAstRawString; Start: LongInt; InferName: Boolean = True): TVariableProxy;
    function ExpressionFromLiteral(Token: TToken; Start: LongInt): TExpression;
    function ExpressionListToExpression(const List: TExpressionList): TExpression;
    function NewThrowReferenceError(Message: TMessageTemplate; Start: LongInt): TExpression;
    function RewriteInvalidReferenceExpression(Expression: TExpression; Start, Stop: LongInt;
      Message: TMessageTemplate; EarlyError: Boolean): TExpression;
    function ParseRegExpLiteral: TExpression;
    function ParseBindingPattern: TExpression;
    function ParsePrimaryExpression: TExpression;
    function ParseParenthesized(Start: LongInt): TExpression;
    function ParseExpression: TExpression;
    function ParseAssignmentExpression: TExpression;
    function ParseConditionalChainAssignmentExpression: TExpression;
    function ParseExpressionCoverGrammar: TExpression;
    { with a certain FAcceptIn }
    function ParseAssignmentExpressionWithIn(AcceptIn: Boolean): TExpression;
    function ParseExpressionCoverGrammarWithIn: TExpression;
    function ParseArrowParametersWithRest(var List: TExpressionList; var Accumulation: TAccumulationScope;
      SeenVariables: LongInt): TExpression;
    function ParseAssignmentExpressionCoverGrammar: TExpression;
    function ParseConditionalChainAssignmentExpressionCoverGrammar: TExpression;
    function ParseAssignmentExpressionContinuation(Start: LongInt; Expression: TExpression): TExpression;
    function ParseArrowFunctionContinuation(Start: LongInt; Expression: TExpression): TExpression;
    function ParsePossibleDestructuringSubPattern(Accumulation: PAccumulationScope): TExpression;
    function ParseArrayLiteral: TExpression;
    function ParseProperty(var Info: TParsePropertyInfo): TExpression;
    function ParseObjectPropertyDefinition(var Info: TParsePropertyInfo; var HasSeenProto: Boolean):
      TObjectLiteralProperty;
    function ParseObjectLiteral: TExpression;
    procedure ParseArguments(out Arguments: TExpressionList; out HasSpread: Boolean; MaybeArrow: Boolean = False);
    function ParseYieldExpression: TExpression;
    function ParseConditionalExpression: TExpression;
    function ParseConditionalChainExpression(Condition: TExpression; ConditionPosition: LongInt): TExpression;
    function ParseLogicalExpression: TExpression;
    function ParseCoalesceExpression(Expression: TExpression): TExpression;
    function ParseBinaryContinuation(X: TExpression; Precedence, Precedence1: LongInt): TExpression;
    function ParseBinaryExpression(Precedence: LongInt): TExpression;
    function ShortcutLiteralBinaryExpression(var X: TExpression; Y: TExpression; Op: TToken;
      APosition: LongInt): Boolean;
    function ShortcutStringLiteralAppendExpression(var X: TExpression; Y: TExpression): Boolean;
    function CollapseNaryExpression(var X: TExpression; Y: TExpression; Op: TToken; APosition: LongInt): Boolean;
    function BuildUnaryExpression(Expression: TExpression; Op: TToken; APosition: LongInt): TExpression;
    function ParseUnaryOrPrefixExpression: TExpression;
    function ParseAwaitExpression: TExpression;
    function ParseUnaryExpression: TExpression;
    function ParsePostfixExpression: TExpression;
    function ParseLeftHandSideExpression: TExpression;
    function ParseLeftHandSideContinuation(Expression: TExpression): TExpression;
    function ParseAsyncCallOrArrowHead(Expression: TExpression; out IsArrowHead: Boolean): TExpression;
    function ParseMemberWithNewExpression: TExpression;
    function ParseMemberExpression: TExpression;
    function ParseMemberExpressionContinuation(Expression: TExpression): TExpression;
    function ParseImportExpressions: TExpression;
    function ParseSuperExpression: TExpression;
    function NewSuperCallReference(APosition: LongInt): TSuperCallReference;
    function ParseNewTargetExpression: TExpression;
    function ParseTemplateLiteral(Tag: TExpression; Start: LongInt; IsTagged: Boolean): TExpression;
    function ParseV8Intrinsic: TExpression;
    function CheckPossibleEvalCall(Expression: TExpression; IsOptionalCall: Boolean): Boolean;

    { --- functions --- }
    procedure SetFunctionName(Value: TExpression; Name: TAstRawString; Prefix: TAstRawString = nil);
    procedure SetFunctionNameFromProperty(Literal: TLiteralProperty; Name: TAstRawString; Prefix: TAstRawString = nil);
    procedure SetFunctionNameFromIdentifier(Value, Identifier: TExpression);
    function NewFunctionLiteral(Name: TAstRawString; Scope: TDeclarationScope; const Body: TStatementList;
      ExpectedPropertyCount, ParameterCount, FunctionLength: LongInt; HasDuplicateParameters: Boolean;
      SyntaxKind: TFunctionSyntaxKind; IsEager: Boolean; APosition: LongInt; HasBraces: Boolean; Id: LongInt):
      TFunctionLiteral;
    { with all that has to be moved }
    procedure Reindex(Expression: TExpression);
    procedure ParseFormalParameter(Parameters: TFormalParameters);
    procedure ParseFormalParameterList(Parameters: TFormalParameters);
    procedure AddFormalParameter(Parameters: TFormalParameters; Pattern, Initializer: TExpression;
      InitializerEndPosition: LongInt; IsRest: Boolean);
    procedure DeclareFormalParameters(Parameters: TFormalParameters);
    procedure AddArrowFunctionFormalParameters(Parameters: TFormalParameters; Expression: TExpression;
      Stop: LongInt);
    procedure DeclareArrowFunctionFormalParameters(Parameters: TFormalParameters; Expression: TExpression;
      const Location: TScriptLocation);
    procedure ValidateFormalParameters(Mode: TLanguageMode; Parameters: TFormalParameters; AllowDuplicates: Boolean);
    procedure CheckArityRestrictions(Count: LongInt; Kind: TFunctionKind; HasRest: Boolean; Start, Stop: LongInt);
    procedure CheckFunctionName(Mode: TLanguageMode; Name: TAstRawString; Validity: TFunctionNameValidity;
      const Location: TScriptLocation);
    function BuildParameterInitializationBlock(Parameters: TFormalParameters): TBlock;
    procedure InsertShadowingVarBindingInitializers(InnerBlock: TBlock);
    function BuildInitialYield: TExpression;
    { Statements up to EndToken, or one expression }
    procedure ParseFunctionBody(out Body: TStatementList; Name: TAstRawString; Parameters: TFormalParameters;
      Kind: TFunctionKind; SyntaxKind: TFunctionSyntaxKind; IsExpression: Boolean);
    procedure ParseFunction(out Body: TStatementList; Name: TAstRawString; Kind: TFunctionKind;
      SyntaxKind: TFunctionSyntaxKind; Scope: TDeclarationScope; out State: TFunctionState;
      out Parameters: TFormalParameters);
    function ParseFunctionLiteral(Name: TAstRawString; const NameLocation: TScriptLocation;
      NameValidity: TFunctionNameValidity; Kind: TFunctionKind; FunctionTokenPosition: LongInt;
      SyntaxKind: TFunctionSyntaxKind; Mode: TLanguageMode): TFunctionLiteral;
    function ParseArrowFunctionLiteral(Parameters: TFormalParameters; Id: LongInt;
      CouldBeImmediatelyInvoked: Boolean): TFunctionLiteral;
    function ParseFunctionExpression: TExpression;
    function ParseAsyncFunctionLiteral: TExpression;
    function DefaultConstructor(Name: TAstRawString; CallsSuper: Boolean; APosition: LongInt): TFunctionLiteral;

    { --- classes --- }
    procedure StartClassInfo(out Info: TClassInfo);
    function EnsureStaticElementsScope(var Info: TClassInfo; Start, Id: LongInt): TDeclarationScope;
    function EnsureInstanceMembersScope(var Info: TClassInfo; Start, Id: LongInt): TDeclarationScope;
    function ParseClassExpression: TExpression;
    function ParseClassLiteral(Name: TAstRawString; const NameLocation: TScriptLocation;
      NameIsStrictReserved: Boolean; ClassTokenPosition: LongInt): TExpression;
    function ParseClassLiteralWithin(ClassScope: TClassScope; Name: TAstRawString; ClassTokenPosition: LongInt):
      TExpression;
    procedure ParseClassLiteralBody(var Info: TClassInfo; Name: TAstRawString; ClassTokenPosition: LongInt;
      EndToken: TToken);
    { False if there is an error }
    function ParseClassMember(var Info: TClassInfo; Name: TAstRawString; ClassTokenPosition: LongInt;
      HasExtends: Boolean; var ExpectedArguments: LongInt): Boolean;
    function ParseCurrentSymbolAsClassFieldOrMethod(var Info: TParsePropertyInfo; out Name: TExpression): Boolean;
    function ParseClassPropertyDefinition(var ClassInfo: TClassInfo; var Info: TParsePropertyInfo;
      HasExtends: Boolean): TClassLiteralProperty;
    function ParseMemberInitializer(var Info: TClassInfo; Start, Id: LongInt; IsStatic: Boolean): TExpression;
    function ParseClassStaticBlock(var Info: TClassInfo): TBlock;
    procedure CheckClassMethodName(Name: TAstRawString; Kind: TParsePropertyKind; Flags: TParseFunctionFlags;
      IsStatic: Boolean; var HasSeenConstructor: Boolean);
    procedure CheckClassFieldName(Name: TAstRawString; IsStatic: Boolean);
    function CreateSyntheticContextVariableProxy(Scope: TClassScope; const Info: TClassInfo; Name: TAstRawString;
      IsStatic: Boolean): TVariableProxy;
    function CreatePrivateNameVariable(Scope: TClassScope; Mode: TVariableMode; IsStatic: Boolean;
      Name: TAstRawString): TVariableProxy;
    procedure AddInstanceFieldOrStaticElement(Member: TClassLiteralProperty; var Info: TClassInfo; IsStatic: Boolean);
    procedure DeclarePublicClassField(Member: TClassLiteralProperty; IsStatic, IsComputedName: Boolean;
      var Info: TClassInfo);
    procedure DeclarePrivateClassMember(Name: TAstRawString; Member: TClassLiteralProperty; IsStatic: Boolean;
      var Info: TClassInfo);
    procedure DeclarePublicClassMethod(ClassName: TAstRawString; Member: TClassLiteralProperty;
      IsConstructor: Boolean; var Info: TClassInfo);
    function CreateInitializerFunction(ClassName: TAstRawString; Scope: TDeclarationScope; Id: LongInt;
      Statement: TStatement): TFunctionLiteral;
    function CreateStaticElementsInitializer(Name: TAstRawString; const Info: TClassInfo): TFunctionLiteral;
    function CreateInstanceMembersInitializer(Name: TAstRawString; const Info: TClassInfo): TFunctionLiteral;
    function RewriteClassLiteral(ClassScope: TClassScope; Name: TAstRawString; var Info: TClassInfo;
      APosition: LongInt): TExpression;

    { --- statements. They return nil if there is an error --- }
    function IgnoreCompletion(Statement: TStatement): TBlock;
    procedure ParseStatementList(var Body: TStatementList; EndToken: TToken);
    function ParseStatementListItem: TStatement;
    function ParseStatement(Labels: PAstStringList; OwnLabels: PAstStringList = nil;
      AllowLabelledFunction: Boolean = False): TStatement;
    function ParseBlock(Labels: PAstStringList; Scope: TScope = nil): TBlock;
    function ParseScopedStatement(Labels: PAstStringList): TStatement;
    procedure ParseVariableDeclarations(Context: TVariableDeclarationContext; out Info: TDeclarationParsingResult;
      Names: PAstStringList);
    { False if there is an error }
    function ParseVariableDeclaration(Context: TVariableDeclarationContext; var Info: TDeclarationParsingResult;
      TargetScope: TScope; var FirstDeclaration: LongInt): Boolean;
    function ParseVariableStatement(Context: TVariableDeclarationContext; Names: PAstStringList): TStatement;
    function BuildInitializationBlock(const Info: TDeclarationParsingResult): TBlock;
    procedure InitializeVariables(var Statements: TStatementList; const Pair: TDeclarationPair);
    function ParseHoistableDeclaration(Names: PAstStringList; DefaultExport: Boolean): TStatement; overload;
    function ParseHoistableDeclaration(APosition: LongInt; Flags: TParseFunctionFlags; Names: PAstStringList;
      DefaultExport: Boolean): TStatement; overload;
    function ParseFunctionDeclaration: TStatement;
    function ParseAsyncFunctionDeclaration(Names: PAstStringList; DefaultExport: Boolean): TStatement;
    function ParseClassDeclaration(Names: PAstStringList; DefaultExport: Boolean): TStatement;
    function DeclareFunction(Name: TAstRawString; Func: TFunctionLiteral; Mode: TVariableMode; Kind: TVariableKind;
      Start, Stop: LongInt; Names: PAstStringList): TStatement;
    function ParseDebuggerStatement: TStatement;
    function ParseExpressionOrLabelledStatement(Labels, OwnLabels: PAstStringList; AllowLabelledFunction: Boolean):
      TStatement;
    function ParseIfStatement(Labels: PAstStringList): TStatement;
    function ParseContinueStatement: TStatement;
    function ParseBreakStatement(Labels: PAstStringList): TStatement;
    function ParseReturnStatement: TStatement;
    function BuildReturnStatement(Expression: TExpression; Start: LongInt;
      Stop: LongInt = TReturnStatement.kFunctionLiteralReturnPosition): TStatement;
    function ParseWithStatement(Labels: PAstStringList): TStatement;
    function ParseDoWhileStatement(Labels, OwnLabels: PAstStringList): TStatement;
    function ParseWhileStatement(Labels, OwnLabels: PAstStringList): TStatement;
    function ParseThrowStatement: TStatement;
    function ParseSwitchStatement(Labels: PAstStringList): TStatement;
    function ParseCaseClause(var DefaultSeen: Boolean): TCaseClause;
    function RewriteSwitchStatement(Switch: TSwitchStatement; Scope: TScope): TStatement;
    function ParseTryStatement: TStatement;
    { False if there is an error }
    function ParseCatchWithBinding(var Info: TCatchInfo; out Block: TBlock): Boolean;
    function ParseCatchBinding(var Info: TCatchInfo; out Block: TBlock): Boolean;
    function ParseForStatement(Labels, OwnLabels: PAstStringList): TStatement;
    function ParseForStatementWithin(Labels, OwnLabels: PAstStringList): TStatement;
    function ParseForWithLexicalDeclarations(var Info: TForInfo; StatementPosition: LongInt; WithUsing: Boolean;
      Labels, OwnLabels: PAstStringList): TStatement;
    { an expression, or what is before in and of. nil if there is an error }
    function ParseForInitializer(var Info: TForInfo; StartsWithLet: Boolean; out IsForEach: Boolean): TExpression;
    function CheckInOrOf(var Mode: TVisitMode): Boolean;
    function PeekInOrOf: Boolean;
    function ParseForEachStatementWithDeclarations(StatementPosition: LongInt; var Info: TForInfo;
      Labels, OwnLabels: PAstStringList; InnerBlockScope: TScope): TStatement;
    function ParseForEachStatementWithoutDeclarations(StatementPosition: LongInt; Each: TExpression;
      const Info: TForInfo; Labels, OwnLabels: PAstStringList): TStatement;
    function ParseStandardForLoopWithLexicalDeclarations(StatementPosition: LongInt; Init: TStatement;
      var Info: TForInfo; Labels, OwnLabels: PAstStringList): TStatement;
    function ParseStandardForLoop(StatementPosition: LongInt; Labels, OwnLabels: PAstStringList;
      out Condition: TExpression; out NextStatement, Body: TStatement): TForStatement;
    function ParseForAwaitStatement(Labels, OwnLabels: PAstStringList): TStatement;
    function ParseForAwaitStatementWithin(Loop: TForOfStatement): TStatement;
    { the variables of for (... in and for (... of }
    function ParseForAwaitHead(var Info: TForInfo; out Each: TExpression; out HasDeclarations: Boolean): Boolean;
    function RewriteForVarInLegacy(const Info: TForInfo): TBlock;
    procedure DesugarBindingInForEachStatement(var Info: TForInfo; out BodyBlock: TBlock; out Each: TExpression);
    function CreateForEachStatementTDZ(InitBlock: TBlock; const Info: TForInfo): TBlock;
    function DesugarLexicalBindingsInForStatement(Loop: TForStatement; Init: TStatement; Condition: TExpression;
      NextStatement, Body: TStatement; InnerScope: TScope; const Info: TForInfo): TStatement;

    { --- modules --- }
    function Module: TSourceTextModuleDescriptor; inline;
    procedure ParseModuleItemList(var Body: TStatementList);
    function ParseModuleItem: TStatement;
    function ParseModuleSpecifier: TAstRawString;
    procedure ParseImportDeclaration;
    { False if there is an error }
    function ParseNamedImports(out List: TZoneList<TNamedImport>): Boolean;
    function ParseImportAttributes: TImportAttributes;
    function ParseExportDeclaration: TStatement;
    function ParseExportDefault: TStatement;
    procedure ParseExportStar;
    function ParseExportList: TStatement;
    procedure ParseExportClause(out List: TZoneList<TExportClauseData>; out ReservedLocation,
      StringLocation: TScriptLocation);
    function ParseExportSpecifierName: TAstRawString;

    { --- all of it --- }
    procedure InitializeScopeChain;
    function DoParseProgram: TFunctionLiteral;
    procedure ParseWrapped(var Body: TStatementList; OuterScope: TDeclarationScope);
    procedure ParseReplProgram(var Body: TStatementList; Scope: TDeclarationScope);
    function WrapReplResult(Value: TExpression): TExpression;
    function DoParseFunction(Start, Stop, Id: LongInt; Name: TAstRawString): TFunctionLiteral;
    function ParseSingleArrowFunction(Start, Stop, Id: LongInt): TFunctionLiteral;
    function ParseClassForMemberInitialization(Id: LongInt; ClassName: TAstRawString): TFunctionLiteral;
    procedure PostProcess(Literal: TFunctionLiteral);
  public
    constructor Create(const Source: UnicodeString; Info: TParseInfo);
    destructor Destroy; override;
    { These set Literal in Info, or an error in its Errors }
    procedure ParseProgram;
    { the function from Start to Stop, which was parsed together with all of the script before }
    procedure ParseFunctionAlone(Start, Stop, Id: LongInt; const Name: UnicodeString);
  end;

implementation

uses
  base.strings.string_number_conversions, v8.ast_function_literal_id_reindexer, v8.conversions, v8.ieee754,
  v8.regexp_error, v8.regexp_parser, v8.rewriter;

{ numbers that are written in the script are computed with here }
{$Q-}{$R-}{$excessprecision off}{$minfpconstprec 64}

{$I v8.expression_scope.inc}
{$I v8.parser_state.inc}
{$I v8.parser_expressions.inc}
{$I v8.parser_functions.inc}
{$I v8.parser_classes.inc}
{$I v8.parser_statements.inc}
{$I v8.parser_loops.inc}
{$I v8.parser_modules.inc}

end.
