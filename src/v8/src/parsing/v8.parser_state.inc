{ TParser: tokens, errors, scopes and names }

{ --- TParseInfo --- }

constructor TParseInfo.Create;
begin
  inherited Create;
  Zone := TZone.Create;
  ActiveZone := Zone;
  Factory := TAstValueFactory.Create;
  NodeFactory := TAstNodeFactory.Create;
  Errors := TPendingCompilationErrorHandler.Create;
  ParametersEndPosition := kNoSourcePosition;
end;

destructor TParseInfo.Destroy;
begin
  Errors.Free;
  NodeFactory.Free;
  Factory.Free;
  Zone.Free;
  inherited Destroy;
end;

{ --- the records --- }

function TFormalParameter.Name: TAstRawString;
begin
  Result := TVariableProxy(Pattern).Name;
end;

constructor TFormalParameters.Create(AScope: TDeclarationScope);
begin
  Scope := AScope;
  IsSimple := True;
  DuplicateLocation := TScriptLocation.Invalid;
  StrictError.Clear;
end;

function TFormalParameters.Count: LongInt;
begin
  Result := Arity;
  if HasRest then
    Dec(Result);
end;

procedure TFormalParameters.UpdateArityAndFunctionLength(IsOptional, IsRest: Boolean);
begin
  if not IsOptional and not IsRest and (FunctionLength = Arity) then
    Inc(FunctionLength);
  Inc(Arity);
end;

function TFormalParameters.HasDuplicate: Boolean;
begin
  Result := DuplicateLocation.IsValid;
end;

function TFunctionState.Kind: TFunctionKind;
begin
  Result := Scope.FunctionKind;
end;

procedure TParsePropertyInfo.Start(AIsInClass: Boolean; AAccumulationScope: PAccumulationScope);
begin
  AccumulationScope := AAccumulationScope;
  Name := nil;
  FunctionFlags := [];
  Kind := TParsePropertyKind.kNotSet;
  IsInClass := AIsInClass;
  IsComputedName := False;
  IsPrivate := False;
  IsStatic := False;
  IsRest := False;
end;

function TParsePropertyInfo.ParseKindFromToken(Token: TToken): Boolean;
begin
  Result := True;
  case Token of
    TToken.kColon: Kind := TParsePropertyKind.kValue;
    TToken.kComma: Kind := TParsePropertyKind.kShorthand;
    TToken.kRightBrace: Kind := TParsePropertyKind.kShorthandOrClassField;
    TToken.kAssign: Kind := TParsePropertyKind.kAssign;
    TToken.kLeftParen: Kind := TParsePropertyKind.kMethod;
    TToken.kMul, TToken.kSemicolon: Kind := TParsePropertyKind.kClassField;
  else
    Result := False;
  end;
end;

procedure TNextArrowFunctionInfo.Reset;
begin
  Scope := nil;
  FunctionLiteralId := -1;
  StrictParameterError.Clear;
  CouldBeImmediatelyInvoked := False;
end;

{ --- the parser --- }

constructor TParser.Create(const Source: UnicodeString; Info: TParseInfo);
begin
  inherited Create;
  ActiveZone := Info.Zone;
  FInfo := Info;
  FStrings := Info.Factory;
  FNodes := Info.NodeFactory;
  FErrors := Info.Errors;
  FScanner := TScanner.Create(Source, Info.IsModule);
  FNames := TFuncNameInferrer.Create(FStrings);
  FStackLimit := Info.StackLimit;
  FParametersEndPosition := Info.ParametersEndPosition;
  FPositionAfterOpenParenthesis := -1;
  FAcceptIn := True;
  Info.AllowEvalCache := True;
  FHasModuleInScopeChain := Info.IsModule;
  FNextArrowFunction.Reset;
end;

destructor TParser.Destroy;
begin
  FNames.Free;
  FScanner.Free;
  inherited Destroy;
end;

{ --- tokens --- }

function TParser.Peek: TToken;
begin
  Result := FScanner.Following.Token;
end;

function TParser.PeekAhead: TToken;
begin
  Result := FScanner.PeekAhead;
end;

function TParser.Next: TToken;
begin
  Result := FScanner.Next;
end;

procedure TParser.Consume(Token: TToken);
begin
  FScanner.Next;
end;

function TParser.Check(Token: TToken): Boolean;
begin
  Result := Peek = Token;
  if Result then
    FScanner.Next;
end;

procedure TParser.Expect(Token: TToken);
var
  Found: TToken;
begin
  Found := FScanner.Next;
  if Found <> Token then
    ReportUnexpectedToken(Found);
end;

procedure TParser.ExpectSemicolon;
var
  Token: TToken;
begin
  Token := Peek;
  if Token = TToken.kSemicolon then
  begin
    Next;
    Exit;
  end;
  if FScanner.HasLineTerminatorBeforeNext or IsAutoSemicolon(Token) then
    Exit;
  if (FScanner.Current.Token = TToken.kAwait) and not IsAsync then
  begin
    ReportMessage(TMessageTemplate.kAwaitNotInAsyncContext);
    Exit;
  end;
  ReportUnexpectedToken(Next);
end;

function TParser.PeekAnyIdentifier: Boolean;
begin
  Result := IsAnyIdentifier(Peek);
end;

function TParser.PeekContextualKeyword(Name: TAstRawString): Boolean;
begin
  Result := (Peek = TToken.kIdentifier) and not FScanner.Following.ContainsEscapes and
    (FScanner.NextSymbol(FStrings) = Name);
end;

function TParser.PeekContextualKeyword(Token: TToken): Boolean;
begin
  Result := (Peek = Token) and not FScanner.Following.ContainsEscapes;
end;

function TParser.CheckContextualKeyword(Name: TAstRawString): Boolean;
begin
  Result := PeekContextualKeyword(Name);
  if Result then
    Next;
end;

function TParser.CheckContextualKeyword(Token: TToken): Boolean;
begin
  Result := PeekContextualKeyword(Token);
  if Result then
    Next;
end;

procedure TParser.ExpectContextualKeyword(Name: TAstRawString; const FullName: UnicodeString; Position: LongInt);
var
  Start: LongInt;
begin
  Expect(TToken.kIdentifier);
  if FScanner.CurrentSymbol(FStrings) <> Name then
    ReportUnexpectedToken(FScanner.Current.Token);
  if FScanner.Current.ContainsEscapes then
  begin
    Start := Position;
    if Start = -1 then
      Start := Self.Position;
    if FullName = '' then
      ReportMessageAt(LocationFrom(Start), TMessageTemplate.kInvalidEscapedMetaProperty, Name.Text)
    else
      ReportMessageAt(LocationFrom(Start), TMessageTemplate.kInvalidEscapedMetaProperty, FullName);
  end;
end;

procedure TParser.ExpectContextualKeyword(Token: TToken);
begin
  Expect(Token);
  if FScanner.Current.ContainsEscapes then
    ReportUnexpectedToken(TToken.kEscapedKeyword);
end;

function TParser.Position: LongInt;
begin
  Result := FScanner.Current.Location.Start;
end;

function TParser.PeekPosition: LongInt;
begin
  Result := FScanner.Following.Location.Start;
end;

function TParser.EndPosition: LongInt;
begin
  Result := FScanner.Current.Location.Stop;
end;

function TParser.PeekEndPosition: LongInt;
begin
  Result := FScanner.Following.Location.Stop;
end;

function TParser.LocationFrom(Start: LongInt): TScriptLocation;
begin
  Result.Start := Start;
  Result.Stop := FScanner.Current.Location.Stop;
end;

function TParser.GetSymbol: TAstRawString;
begin
  Result := FScanner.CurrentSymbol(FStrings);
end;

function TParser.PeekNextInfoId: LongInt;
begin
  Result := FInfoId + 1;
end;

function TParser.GetNextInfoId: LongInt;
begin
  Inc(FInfoId);
  Result := FInfoId;
end;

{ --- errors --- }

function TParser.HasError: Boolean;
begin
  Result := FScanner.HasParserError;
end;

procedure TParser.CheckStackOverflow;
var
  Here: Byte;
begin
  if PtrUInt(@Here) < FStackLimit then
    SetStackOverflow;
end;

procedure TParser.SetStackOverflow;
begin
  FScanner.SetParserError;
  FErrors.SetStackOverflow;
end;

procedure TParser.ReportMessage(Message: TMessageTemplate; const Argument0: UnicodeString);
begin
  ReportMessageAt(FScanner.Current.Location, Message, Argument0);
end;

procedure TParser.ReportMessageAt(const Location: TScriptLocation; Message: TMessageTemplate;
  const Argument0, Argument1: UnicodeString);
begin
  FErrors.ReportMessageAt(Location.Start, Location.Stop, Message, Argument0, Argument1);
  FScanner.SetParserError;
end;

procedure TParser.ReportUnexpectedToken(Token: TToken);
begin
  ReportUnexpectedTokenAt(FScanner.Current.Location, Token);
end;

procedure TParser.ReportUnexpectedTokenAt(Location: TScriptLocation; Token: TToken);
var
  Message: TMessageTemplate;
  Argument: UnicodeString;
begin
  Message := TMessageTemplate.kUnexpectedToken;
  Argument := '';
  case Token of
    TToken.kEos:
      Message := TMessageTemplate.kUnexpectedEOS;
    TToken.kSmi, TToken.kNumber, TToken.kBigInt:
      Message := TMessageTemplate.kUnexpectedTokenNumber;
    TToken.kString:
      Message := TMessageTemplate.kUnexpectedTokenString;
    TToken.kPrivateName, TToken.kIdentifier:
      begin
        Message := TMessageTemplate.kUnexpectedTokenIdentifier;
        Argument := GetSymbol.Text;
      end;
    TToken.kAwait, TToken.kEnum:
      Message := TMessageTemplate.kUnexpectedReserved;
    TToken.kLet, TToken.kStatic, TToken.kYield, TToken.kFutureStrictReservedWord:
      begin
        if IsStrict then
          Message := TMessageTemplate.kUnexpectedStrictReserved
        else
          Message := TMessageTemplate.kUnexpectedTokenIdentifier;
        Argument := UnicodeString(RawByteString(kTokenStrings[Token]));
      end;
    TToken.kTemplateSpan, TToken.kTemplateTail:
      Message := TMessageTemplate.kUnexpectedTemplateString;
    TToken.kEscapedStrictReservedWord, TToken.kEscapedKeyword:
      Message := TMessageTemplate.kInvalidEscapedReservedWord;
    TToken.kIllegal:
      if FScanner.Error <> TMessageTemplate.kNone then
      begin
        Message := FScanner.Error;
        Location := FScanner.ErrorLocation;
      end
      else
        Message := TMessageTemplate.kInvalidOrUnexpectedToken;
    TToken.kRegExpLiteral:
      Message := TMessageTemplate.kUnexpectedTokenRegExp;
  else
    Argument := UnicodeString(RawByteString(kTokenStrings[Token]));
  end;
  ReportMessageAt(Location, Message, Argument);
end;

procedure TParser.CheckStrictOctalLiteral(Start, Stop: LongInt);
var
  Octal: TScriptLocation;
begin
  Octal := FScanner.OctalPosition;
  if Octal.IsValid and (Start <= Octal.Start) and (Octal.Stop <= Stop) then
  begin
    ReportMessageAt(Octal, FScanner.OctalMessage);
    FScanner.ClearOctalPosition;
  end;
end;

function TParser.CheckTemplateEscapes(ShouldThrow: Boolean): Boolean;
begin
  if FScanner.Current.InvalidTemplateEscapeMessage = TMessageTemplate.kNone then
    Exit(True);
  if ShouldThrow then
    ReportMessageAt(FScanner.Current.InvalidTemplateEscapeLocation, FScanner.Current.InvalidTemplateEscapeMessage);
  FScanner.ClearInvalidTemplateEscapeMessage;
  Result := ShouldThrow;
end;

{ --- labels --- }

function TParser.ContainsLabel(Labels: PAstStringList; Name: TAstRawString): Boolean;
var
  I: LongInt;
begin
  if Labels <> nil then
    for I := Labels.Count - 1 downto 0 do
      if Labels.Items[I] = Name then
        Exit(True);
  Result := False;
end;

function NewStringList: PAstStringList;
begin
  Result := ActiveZone.Allocate(SizeOf(TAstStringList));
  Result.Clear;
end;

procedure TParser.DeclareLabel(var Labels, OwnLabels: PAstStringList; Name: TAstRawString);
var
  Target: PJumpTarget;
  IsThere: Boolean;
begin
  IsThere := ContainsLabel(Labels, Name);
  Target := FFunctionState.Targets;
  while (Target <> nil) and not IsThere do
  begin
    IsThere := ContainsLabel(Target.Labels, Name);
    Target := Target.Previous;
  end;
  if IsThere then
  begin
    ReportMessage(TMessageTemplate.kLabelRedeclaration, Name.Text);
    Exit;
  end;
  if Labels = nil then
  begin
    Labels := NewStringList;
    OwnLabels := NewStringList;
  end
  else if OwnLabels = nil then
    OwnLabels := NewStringList;
  Labels.Add(Name);
  OwnLabels.Add(Name);
end;

procedure TParser.EnterTarget(out Target: TJumpTarget; Statement: TBreakableStatement; Labels,
  OwnLabels: PAstStringList; IsForAnonymous: Boolean);
begin
  Target.Previous := FFunctionState.Targets;
  Target.Statement := Statement;
  Target.Labels := Labels;
  Target.OwnLabels := OwnLabels;
  Target.IsForAnonymous := IsForAnonymous;
  FFunctionState.Targets := @Target;
end;

procedure TParser.LeaveTarget(const Target: TJumpTarget);
begin
  FFunctionState.Targets := Target.Previous;
end;

function TParser.LookupBreakTarget(Name: TAstRawString): TBreakableStatement;
var
  Target: PJumpTarget;
begin
  Target := FFunctionState.Targets;
  while Target <> nil do
  begin
    if (Name = nil) and Target.IsForAnonymous or (Name <> nil) and ContainsLabel(Target.Labels, Name) then
      Exit(Target.Statement);
    Target := Target.Previous;
  end;
  Result := nil;
end;

function TParser.LookupContinueTarget(Name: TAstRawString): TIterationStatement;
var
  Target: PJumpTarget;
begin
  Target := FFunctionState.Targets;
  while Target <> nil do
  begin
    if Target.Statement.IsIterationStatement and ((Name = nil) or ContainsLabel(Target.OwnLabels, Name)) then
      Exit(TIterationStatement(Target.Statement));
    Target := Target.Previous;
  end;
  Result := nil;
end;

{ --- functions around what is parsed --- }

procedure TParser.EnterFunction(out State: TFunctionState; Scope: TDeclarationScope);
begin
  State.Outer := FFunctionState;
  State.OuterScope := FScope;
  State.Scope := Scope;
  State.Targets := nil;
  State.ExpectedPropertyCount := 0;
  State.SuspendCount := 0;
  State.LoopNestingDepth := 0;
  State.NextFunctionIsLikelyCalled := False;
  State.PreviousFunctionWasLikelyCalled := False;
  State.ContainsFunctionOrEval := False;
  State.OuterHasGeneratorInChain := FHasGeneratorInScopeChain;
  if State.Outer <> nil then
  begin
    State.Outer.PreviousFunctionWasLikelyCalled := State.Outer.NextFunctionIsLikelyCalled;
    State.Outer.NextFunctionIsLikelyCalled := False;
  end;
  FScope := Scope;
  FFunctionState := @State;
  if IsGeneratorFunction(Scope.FunctionKind) then
    FHasGeneratorInScopeChain := True;
end;

procedure TParser.LeaveFunction(const State: TFunctionState);
begin
  FFunctionState := State.Outer;
  FScope := State.OuterScope;
  FHasGeneratorInScopeChain := State.OuterHasGeneratorInChain;
end;

{ --- scopes --- }

function TParser.NewScope(ScopeType: TScopeType): TScope;
begin
  Result := TScope.Create(FScope, ScopeType);
end;

function TParser.NewVarBlockScope: TDeclarationScope;
begin
  Result := TDeclarationScope.Create(FScope, TScopeType.BLOCK_SCOPE);
end;

function TParser.NewFunctionScope(Kind: TFunctionKind): TDeclarationScope;
begin
  Result := TDeclarationScope.Create(FScope, TScopeType.FUNCTION_SCOPE, Kind);
  FFunctionState.ContainsFunctionOrEval := True;
  if not IsArrowFunction(Kind) then
    Result.DeclareDefaultFunctionVariables(FStrings);
end;

function TParser.LanguageMode: TLanguageMode;
begin
  Result := FScope.LanguageMode;
end;

function TParser.IsStrict: Boolean;
begin
  Result := FScope.LanguageMode = TLanguageMode.kStrict;
end;

procedure TParser.RaiseLanguageMode(Mode: TLanguageMode);
begin
  if Mode > FScope.LanguageMode then
    FScope.LanguageMode := Mode;
end;

function TParser.IsGenerator: Boolean;
begin
  Result := IsGeneratorFunction(FFunctionState.Kind);
end;

function TParser.IsAsync: Boolean;
begin
  Result := IsAsyncFunction(FFunctionState.Kind);
end;

function TParser.IsAwaitAllowed: Boolean;
begin
  Result := IsAsync or IsModule(FFunctionState.Kind);
end;

function TParser.IsAwaitAsIdentifierDisallowed: Boolean;
begin
  Result := IsAwaitAsIdentifierDisallowed(FFunctionState.Kind);
end;

function TParser.IsAwaitAsIdentifierDisallowed(Kind: TFunctionKind): Boolean;
begin
  Result := FInfo.IsModule or IsAsyncFunction(Kind) or IsClassStaticInitializerFunction(Kind);
end;

function TParser.IsUsingAllowed: Boolean;
begin
  { not at the top of a script or of an eval, and not directly in a case }
  Result := not (FScope.ScopeType in [TScopeType.SCRIPT_SCOPE, TScopeType.EVAL_SCOPE]) and not FScope.IsNonlinear;
end;

function TParser.IsNextUsingKeyword(IsAwaitUsing: Boolean): Boolean;
var
  Token: TToken;
begin
  if IsAwaitUsing then
    Token := FScanner.PeekAheadAhead
  else
    Token := PeekAhead;
  case Token of
    TToken.kIdentifier, TToken.kStatic, TToken.kLet, TToken.kYield, TToken.kAwait, TToken.kGet, TToken.kSet,
      TToken.kUsing, TToken.kAccessor, TToken.kAsync:
      Result := True;
    TToken.kOf:
      { for (using of of [])  is no declaration, for (using of = ... is one }
      Result := IsAwaitUsing or (FScanner.PeekAheadAhead = TToken.kAssign);
    TToken.kFutureStrictReservedWord, TToken.kEscapedStrictReservedWord:
      Result := not IsStrict;
  else
    Result := False;
  end;
end;

function TParser.StartsWithUsingOrAwaitUsing: Boolean;
begin
  Result := (Peek = TToken.kUsing) and not FScanner.HasLineTerminatorAfterNext and IsNextUsingKeyword(False) or
    IsAwaitAllowed and (Peek = TToken.kAwait) and not FScanner.HasLineTerminatorAfterNext and
    (PeekAhead = TToken.kUsing) and not FScanner.HasLineTerminatorAfterNextNext and IsNextUsingKeyword(True);
end;

function TParser.IsNextLetKeyword: Boolean;
begin
  case PeekAhead of
    TToken.kLeftBrace, TToken.kLeftBracket, TToken.kIdentifier, TToken.kStatic, TToken.kLet, TToken.kYield,
      TToken.kAwait, TToken.kGet, TToken.kSet, TToken.kOf, TToken.kUsing, TToken.kAccessor, TToken.kAsync:
      Result := True;
    TToken.kFutureStrictReservedWord, TToken.kEscapedStrictReservedWord:
      Result := not IsStrict;
  else
    Result := False;
  end;
end;

procedure TParser.UseThis;
var
  ClosureScope, ReceiverScope: TDeclarationScope;
begin
  ClosureScope := FScope.GetClosureScope;
  if ClosureScope.IsFromScopeInfo then
    { the initialisation of a class's members, of which only that function is needed }
    Exit;
  ReceiverScope := ClosureScope.GetReceiverScope;
  ReceiverScope.Receiver.SetIsUsed;
  if ClosureScope = ReceiverScope then
    { it may still turn out to be in the parameters of an arrow function }
    FExpressionScope.RecordThisUse
  else
  begin
    ClosureScope.HasOwnThisReference := True;
    ReceiverScope.Receiver.ForceContextAllocation;
  end;
end;

{ --- variables --- }

function TParser.NewUnresolved(Name: TAstRawString; Position: LongInt): TVariableProxy;
begin
  Result := FScope.NewUnresolved(Name, Position);
end;

function TParser.NewTemporary(Name: TAstString): TVariable;
begin
  Result := FScope.NewTemporary(FStrings[Name]);
end;

function TParser.DeclareVariable(Name: TAstRawString; Kind: TVariableKind; Mode: TVariableMode;
  Init: TInitializationFlag; Scope: TScope; out WasAdded: Boolean; Start, Stop: LongInt): TVariable;
var
  Declaration: TVariableDeclaration;
begin
  if (Mode = TVariableMode.kVar) and not Scope.IsDeclarationScope then
    Declaration := TVariableDeclaration.Create(Start, Scope)
  else
    Declaration := TVariableDeclaration.Create(Start);
  Declare(Declaration, Name, Kind, Mode, Init, Scope, WasAdded, Start, Stop);
  Result := Declaration.Variable;
end;

procedure TParser.Declare(Declaration: TDeclaration; Name: TAstRawString; Kind: TVariableKind; Mode: TVariableMode;
  Init: TInitializationFlag; Scope: TScope; out WasAdded: Boolean; Start, Stop: LongInt);
var
  IsRedefinition, IsAllowed: Boolean;
begin
  IsAllowed := True;
  Scope.DeclareVariable(Declaration, Name, Mode, Kind, Init, WasAdded, IsRedefinition, IsAllowed);
  if IsAllowed then
    Exit;
  if Stop = kNoSourcePosition then
    Stop := Start + 1;
  if Kind = TVariableKind.PARAMETER_VARIABLE then
    ReportMessageAt(TScriptLocation.Create(Start, Stop), TMessageTemplate.kParamDupe)
  else
    ReportMessageAt(TScriptLocation.Create(Start, Stop), TMessageTemplate.kVarRedeclaration, Name.Text);
end;

procedure TParser.DeclareUnboundVariable(Name: TAstRawString; Mode: TVariableMode; Init: TInitializationFlag;
  APosition: LongInt);
var
  WasAdded: Boolean;
begin
  DeclareVariable(Name, TVariableKind.NORMAL_VARIABLE, Mode, Init, FScope, WasAdded, APosition, EndPosition);
end;

function TParser.DeclareBoundVariable(Name: TAstRawString; Mode: TVariableMode; APosition: LongInt): TVariableProxy;
var
  WasAdded: Boolean;
begin
  Result := TVariableProxy.Create(Name, Position);
  Result.BindTo(DeclareVariable(Name, TVariableKind.NORMAL_VARIABLE, Mode, DefaultInitializationFlag(Mode), FScope,
    WasAdded, APosition, EndPosition));
end;

procedure TParser.DeclareAndBindVariable(Proxy: TVariableProxy; Kind: TVariableKind; Mode: TVariableMode;
  Scope: TScope; out WasAdded: Boolean; InitializerPosition: LongInt; MarkUsed: Boolean);
var
  Variable: TVariable;
begin
  Variable := DeclareVariable(Proxy.Name, Kind, Mode, DefaultInitializationFlag(Mode), Scope, WasAdded,
    Proxy.Position, kNoSourcePosition);
  Variable.InitializerPosition := InitializerPosition;
  Proxy.BindTo(Variable, MarkUsed);
end;

procedure TParser.CheckConflictingVarDeclarations(Scope: TDeclarationScope);
var
  Declaration: TDeclaration;
  Location: TScriptLocation;
begin
  { also after an error, as this one may be before it }
  Declaration := Scope.CheckConflictingVarDeclarations;
  if Declaration = nil then
    Exit;
  Location := TScriptLocation.Invalid;
  if Declaration.Position <> kNoSourcePosition then
    Location := TScriptLocation.Create(Declaration.Position, Declaration.Position + 1);
  ReportMessageAt(Location, TMessageTemplate.kVarRedeclaration, Declaration.Variable.Name.Text);
end;

procedure TParser.ReportVarRedeclarationIn(Name: TAstRawString; Scope: TScope);
var
  Location: TScriptLocation;
  I, Start: LongInt;
begin
  for I := 0 to Scope.Declarations.Count - 1 do
    if Scope.Declarations[I].Variable.Name = Name then
    begin
      Start := Scope.Declarations[I].Position;
      Location := TScriptLocation.Invalid;
      if Start <> kNoSourcePosition then
        Location := TScriptLocation.Create(Start, Start + Name.Length);
      ReportMessageAt(Location, TMessageTemplate.kVarRedeclaration, Name.Text);
      Exit;
    end;
end;

procedure TParser.InsertSloppyBlockFunctionVarBindings(Scope: TDeclarationScope);
begin
  { an eval at the top declares its functions when it runs }
  if Scope.IsEvalScope and (Scope.OuterScope = FOriginalScope) then
    Exit;
  Scope.HoistSloppyBlockFunctions;
end;

procedure TParser.PrepareGeneratorVariables;
begin
  FFunctionState.Scope.DeclareGeneratorObjectVar(FStrings[TAstString.kDotGeneratorObjectString]);
end;

procedure TParser.SetInitializerPositions(Scope: TScope; First, APosition: LongInt);
var
  I: LongInt;
begin
  for I := First to Scope.Declarations.Count - 1 do
    Scope.Declarations[I].Variable.InitializerPosition := APosition;
end;

{ --- names --- }

function TParser.IsArguments(Name: TAstRawString): Boolean;
begin
  Result := Name = FStrings[TAstString.kArgumentsString];
end;

function TParser.IsEvalOrArguments(Name: TAstRawString): Boolean;
begin
  Result := (Name = FStrings[TAstString.kEvalString]) or IsArguments(Name);
end;

function TParser.IsIdentifier(Expression: TExpression): Boolean;
begin
  Result := Expression.IsVariableProxy and not TVariableProxy(Expression).IsNewTarget;
end;

function TParser.AsIdentifier(Expression: TExpression): TAstRawString;
begin
  Result := TVariableProxy(Expression).Name;
end;

function TParser.IsAssignableIdentifier(Expression: TExpression): Boolean;
begin
  Result := IsIdentifier(Expression) and not (IsStrict and IsEvalOrArguments(AsIdentifier(Expression)));
end;

function TParser.IsValidReferenceExpression(Expression: TExpression): Boolean;
begin
  Result := IsAssignableIdentifier(Expression) or Expression.IsProperty;
end;

function TParser.IsStringLiteral(Statement: TStatement): Boolean;
begin
  Result := (Statement.NodeType = TNodeType.kExpressionStatement) and
    TExpressionStatement(Statement).Expression.IsStringLiteral;
end;

function TParser.ClassifyPropertyIdentifier(Token: TToken; const Info: TParsePropertyInfo): Boolean;
begin
  Result := False;
  if (Token >= TToken.kIdentifier) and (Token <= TToken.kAsync) then
  begin
    if IsArguments(Info.Name) and FScope.ShouldBanArguments then
      ReportMessage(TMessageTemplate.kArgumentsDisallowedInInitializerAndStaticBlock)
    else
      Result := True;
    Exit;
  end;
  if not IsValidIdentifier(Token, LanguageMode, IsGenerator, IsAwaitAsIdentifierDisallowed) then
  begin
    ReportUnexpectedToken(Token);
    Exit;
  end;
  if Token = TToken.kAwait then
    FExpressionScope.RecordAsyncArrowParametersError(FScanner.Following.Location,
      TMessageTemplate.kAwaitBindingIdentifier);
  Result := True;
end;

function TParser.ParseAndClassifyIdentifier(Token: TToken): TAstRawString;
begin
  if (Token >= TToken.kIdentifier) and (Token <= TToken.kAsync) then
  begin
    Result := GetSymbol;
    if IsArguments(Result) and FScope.ShouldBanArguments then
    begin
      ReportMessage(TMessageTemplate.kArgumentsDisallowedInInitializerAndStaticBlock);
      Result := FStrings[TAstString.kEmptyString];
    end;
    Exit;
  end;
  if not IsValidIdentifier(Token, LanguageMode, IsGenerator, IsAwaitAsIdentifierDisallowed) then
  begin
    ReportUnexpectedToken(Token);
    Exit(FStrings[TAstString.kEmptyString]);
  end;
  if Token = TToken.kAwait then
    FExpressionScope.RecordAsyncArrowParametersError(FScanner.Current.Location,
      TMessageTemplate.kAwaitBindingIdentifier)
  else
    FExpressionScope.RecordStrictModeParameterError(FScanner.Current.Location,
      TMessageTemplate.kUnexpectedStrictReserved);
  Result := GetSymbol;
end;

function TParser.ParseIdentifier(Kind: TFunctionKind): TAstRawString;
var
  Token: TToken;
begin
  Token := Next;
  if not IsValidIdentifier(Token, LanguageMode, IsGeneratorFunction(Kind), IsAwaitAsIdentifierDisallowed(Kind)) then
  begin
    ReportUnexpectedToken(Token);
    Exit(FStrings[TAstString.kEmptyString]);
  end;
  Result := GetSymbol;
end;

function TParser.ParseIdentifier: TAstRawString;
begin
  Result := ParseIdentifier(FFunctionState.Kind);
end;

function TParser.ParseNonRestrictedIdentifier: TAstRawString;
begin
  Result := ParseIdentifier;
  if IsStrict and IsEvalOrArguments(Result) then
    ReportMessage(TMessageTemplate.kStrictEvalArguments);
end;

function TParser.ParsePropertyName: TAstRawString;
var
  Token: TToken;
begin
  Token := Next;
  if IsPropertyName(Token) then
    Exit(GetSymbol);
  ReportUnexpectedToken(Token);
  Result := FStrings[TAstString.kEmptyString];
end;

function TParser.IsExtraordinaryPrivateNameAccessAllowed: Boolean;
var
  Scope: TScope;
begin
  if not FInfo.IsReplMode then
    Exit(False);
  { the console may use them outside of the class, but only at the top }
  Scope := FScope;
  while Scope.ScopeType = TScopeType.EVAL_SCOPE do
    Scope := Scope.OuterScope;
  case Scope.ScopeType of
    TScopeType.REPL_MODE_SCOPE, TScopeType.SCRIPT_SCOPE, TScopeType.MODULE_SCOPE: Result := True;
    TScopeType.FUNCTION_SCOPE: Result := FInfoId = kFunctionLiteralIdTopLevel;
  else
    Result := False;
  end;
end;

function TParser.ParsePropertyOrPrivatePropertyName: TExpression;
var
  Start: LongInt;
  Name: TAstRawString;
  Token: TToken;
  Iterator: TPrivateNameScopeIterator;
begin
  Start := Position;
  Token := Next;
  if IsPropertyName(Token) then
  begin
    Name := GetSymbol;
    Result := TLiteral.CreateString(Name, Start);
  end
  else if Token = TToken.kPrivateName then
  begin
    { in the arguments of a function that is parsed alone the class may be missing, but then all was checked before }
    Iterator.Start(FScope);
    Name := GetSymbol;
    if Iterator.Done and not IsExtraordinaryPrivateNameAccessAllowed then
    begin
      ReportMessageAt(TScriptLocation.Create(Start, Start + 1), TMessageTemplate.kInvalidPrivateFieldResolution,
        Name.Text);
      Exit(FNodes.FailureExpression);
    end;
    Result := TVariableProxy.Create(Name, Start);
    Iterator.AddUnresolvedPrivateName(TVariableProxy(Result));
  end
  else
  begin
    ReportUnexpectedToken(Token);
    Exit(FNodes.FailureExpression);
  end;
  FNames.PushLiteralName(Name);
end;

procedure TParser.ClassifyParameter(Name: TAstRawString; Start, Stop: LongInt);
begin
  if IsEvalOrArguments(Name) then
    FExpressionScope.RecordStrictModeParameterError(TScriptLocation.Create(Start, Stop),
      TMessageTemplate.kStrictEvalArguments);
end;

procedure TParser.ClassifyArrowParameter(var Accumulation: TAccumulationScope; Start: LongInt;
  Parameter: TExpression);
begin
  Accumulation.Accumulate;
  if Parameter.IsParenthesized or not (IsIdentifier(Parameter) or Parameter.IsPattern or Parameter.IsAssignment) then
    FExpressionScope.RecordDeclarationError(LocationFrom(Start), TMessageTemplate.kInvalidDestructuringTarget)
  else if IsIdentifier(Parameter) then
    ClassifyParameter(AsIdentifier(Parameter), Start, EndPosition)
  else
    FExpressionScope.RecordNonSimpleParameter;
end;
