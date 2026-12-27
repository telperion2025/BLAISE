{ TParser: functions and their parameters }

{ --- names --- }

{ let a = function() makes a the name of the function }
procedure TParser.SetFunctionName(Value: TExpression; Name, Prefix: TAstRawString);
var
  Func: TFunctionLiteral;
begin
  { only those that have no name yet }
  if not (Value.IsAnonymousFunctionDefinition or Value.IsConciseMethodDefinition or
    Value.IsAccessorFunctionDefinition) then
    Exit;
  if Value.IsClassLiteral then
    Func := TClassLiteral(Value).ConstructorFunction
  else
    Func := TFunctionLiteral(Value);
  if Func = nil then
    Exit;
  if Name = nil then
    Func.RawName := nil
  else if Prefix <> nil then
    Func.RawName := FStrings.NewConsString(Prefix, Name)
  else
    Func.RawName := FStrings.NewConsString(Name);
end;

procedure TParser.SetFunctionNameFromProperty(Literal: TLiteralProperty; Name, Prefix: TAstRawString);
begin
  { __proto__: ... is no property }
  if HasError or (Literal is TObjectLiteralProperty) and TObjectLiteralProperty(Literal).IsPrototype then
    Exit;
  { one that is known only when it runs is given then }
  if Literal.NeedsSetFunctionName then
    SetFunctionName(Literal.Value, nil)
  else
    SetFunctionName(Literal.Value, Name, Prefix);
end;

{ a function in brackets is one too, but (a) = function gives no name }
procedure TParser.SetFunctionNameFromIdentifier(Value, Identifier: TExpression);
begin
  if (Identifier <> nil) and Identifier.IsVariableProxy and not Identifier.IsParenthesized then
    SetFunctionName(Value, TVariableProxy(Identifier).Name);
end;

{ eval and the like cannot be names of functions in strict code }
procedure TParser.CheckFunctionName(Mode: TLanguageMode; Name: TAstRawString; Validity: TFunctionNameValidity;
  const Location: TScriptLocation);
begin
  { only known when the body is, as "use strict" may be in it }
  if (Name = nil) or (Validity = TFunctionNameValidity.kSkipFunctionNameCheck) or (Mode = TLanguageMode.kSloppy) then
    Exit;
  if IsEvalOrArguments(Name) then
    ReportMessageAt(Location, TMessageTemplate.kStrictEvalArguments)
  else if Validity = TFunctionNameValidity.kFunctionNameIsStrictReserved then
    ReportMessageAt(Location, TMessageTemplate.kUnexpectedStrictReserved);
end;

{ --- parameters --- }

{ one more parameter }
procedure TParser.AddFormalParameter(Parameters: TFormalParameters; Pattern, Initializer: TExpression;
  InitializerEndPosition: LongInt; IsRest: Boolean);
var
  Parameter: TFormalParameter;
begin
  Parameters.UpdateArityAndFunctionLength(Initializer <> nil, IsRest);
  Parameter := TFormalParameter.Create;
  Parameter.Pattern := Pattern;
  Parameter.Initializer := Initializer;
  Parameter.Position := Position;
  Parameter.InitializerEndPosition := InitializerEndPosition;
  Parameter.IsRest := IsRest;
  Parameters.Params.Add(Parameter);
end;

{ parameters are variables of the function }
procedure TParser.DeclareFormalParameters(Parameters: TFormalParameters);
var
  I: LongInt;
  Each: TFormalParameter;
begin
  if not Parameters.IsSimple then
    Parameters.Scope.MakeParametersNonSimple;
  for I := 0 to Parameters.Params.Count - 1 do
  begin
    Each := Parameters.Params[I];
    if Parameters.IsSimple then
      Parameters.Scope.DeclareParameter(Each.Name, TVariableMode.kVar, Each.IsRest, FStrings, Each.Position)
    else
      { what the script names gets its value from this one }
      Parameters.Scope.DeclareParameter(FStrings[TAstString.kEmptyString], TVariableMode.kTemporary, Each.IsRest,
        FStrings, Each.Position);
  end;
end;

{ one parameter: a name or a pattern, and perhaps a default value }
procedure TParser.ParseFormalParameter(Parameters: TFormalParameters);
var
  Mark, Start, FirstDeclaration, InitializerEnd, I: LongInt;
  Pattern, Initializer: TExpression;
  Variable: TVariable;
begin
  Mark := FNames.Enter;
  Start := PeekPosition;
  FirstDeclaration := FScope.Declarations.Count;
  Pattern := ParseBindingPattern;
  if IsIdentifier(Pattern) then
    ClassifyParameter(AsIdentifier(Pattern), Start, EndPosition)
  else
    Parameters.IsSimple := False;
  Initializer := nil;
  if Check(TToken.kAssign) then
  begin
    Parameters.IsSimple := False;
    if Parameters.HasRest then
    begin
      ReportMessage(TMessageTemplate.kRestDefaultInitializer);
      FNames.Leave(Mark);
      Exit;
    end;
    Initializer := ParseAssignmentExpressionWithIn(True);
    SetFunctionNameFromIdentifier(Initializer, Pattern);
  end;
  InitializerEnd := EndPosition;
  { what the pattern has declared cannot be used before here }
  for I := FirstDeclaration to FScope.Declarations.Count - 1 do
  begin
    Variable := FScope.Declarations[I].Variable;
    { the first value is no assignment, unless it is there twice }
    if Variable.InitializerPosition = kNoSourcePosition then
      Variable.ClearMaybeAssigned;
    Variable.InitializerPosition := InitializerEnd;
  end;
  AddFormalParameter(Parameters, Pattern, Initializer, InitializerEnd, Parameters.HasRest);
  FNames.Leave(Mark);
end;

{ up to the closing bracket }
procedure TParser.ParseFormalParameterList(Parameters: TFormalParameters);
var
  Saved: TFormalParameters;
begin
  Saved := FParameters;
  FParameters := Parameters;
  while Peek <> TToken.kRightParen do
  begin
    Parameters.HasRest := Check(TToken.kEllipsis);
    ParseFormalParameter(Parameters);
    if Parameters.HasRest then
    begin
      Parameters.IsSimple := False;
      { nothing can come behind ... }
      if Peek = TToken.kComma then
        ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kParamAfterRest);
      Break;
    end;
    if not Check(TToken.kComma) then
      Break;
  end;
  FParameters := Saved;
  if HasError then
    Exit;
  { this counts too }
  if Parameters.Arity + 1 > kMaxArguments then
    ReportMessage(TMessageTemplate.kTooManyParameters)
  else
    DeclareFormalParameters(Parameters);
end;

{ (a, b = 1, ...c) was read as an expression }
procedure TParser.AddArrowFunctionFormalParameters(Parameters: TFormalParameters; Expression: TExpression;
  Stop: LongInt);
var
  Nary: TNaryOperation;
  Each, Initializer: TExpression;
  I: LongInt;
  IsRest: Boolean;
begin
  { the list is one node, two expressions are another }
  if Expression.NodeType = TNodeType.kNaryOperation then
  begin
    Nary := TNaryOperation(Expression);
    Each := Nary.First;
    for I := 0 to Nary.Subsequent.Count - 1 do
    begin
      AddArrowFunctionFormalParameters(Parameters, Each, Nary.Subsequent[I].OpPosition);
      Each := Nary.Subsequent[I].Expression;
    end;
    AddArrowFunctionFormalParameters(Parameters, Each, Stop);
    Exit;
  end;
  if Expression.NodeType = TNodeType.kBinaryOperation then
  begin
    AddArrowFunctionFormalParameters(Parameters, TBinaryOperation(Expression).Left, Expression.Position);
    Expression := TBinaryOperation(Expression).Right;
  end;
  { ...c }
  IsRest := Expression.IsSpread;
  if IsRest then
  begin
    Expression := TSpread(Expression).Expression;
    Parameters.HasRest := True;
  end;
  Initializer := nil;
  { b = 1 }
  if Expression.IsAssignment then
  begin
    Initializer := TAssignment(Expression).Value;
    Expression := TAssignment(Expression).Target;
  end;
  AddFormalParameter(Parameters, Expression, Initializer, Stop, IsRest);
end;

{ what was read as an expression becomes the parameters }
procedure TParser.DeclareArrowFunctionFormalParameters(Parameters: TFormalParameters; Expression: TExpression;
  const Location: TScriptLocation);
begin
  { () has nothing }
  if HasError or (Expression.NodeType = TNodeType.kEmptyParentheses) then
    Exit;
  AddArrowFunctionFormalParameters(Parameters, Expression, Location.Stop);
  if Parameters.Arity + 1 > kMaxArguments then
    ReportMessageAt(Location, TMessageTemplate.kMalformedArrowFunParamList)
  else
    DeclareFormalParameters(Parameters);
end;

{ now it is known if the function is strict }
procedure TParser.ValidateFormalParameters(Mode: TLanguageMode; Parameters: TFormalParameters;
  AllowDuplicates: Boolean);
begin
  if not AllowDuplicates and Parameters.HasDuplicate then
    ReportMessageAt(Parameters.DuplicateLocation, TMessageTemplate.kParamDupe);
  if (Mode = TLanguageMode.kStrict) and Parameters.StrictError.Location.IsValid then
    ReportMessageAt(Parameters.StrictError.Location, Parameters.StrictError.Message);
end;

{ a getter has no parameter, a setter exactly one }
procedure TParser.CheckArityRestrictions(Count: LongInt; Kind: TFunctionKind; HasRest: Boolean;
  Start, Stop: LongInt);
var
  Location: TScriptLocation;
begin
  Location := TScriptLocation.Create(Start, Stop);
  if IsGetterFunction(Kind) then
  begin
    if Count <> 0 then
      ReportMessageAt(Location, TMessageTemplate.kBadGetterArity);
  end
  else if IsSetterFunction(Kind) then
  begin
    if Count <> 1 then
      ReportMessageAt(Location, TMessageTemplate.kBadSetterArity);
    if HasRest then
      ReportMessageAt(Location, TMessageTemplate.kBadSetterRestParameter);
  end;
end;

{ let a = parameter 0 === undefined ? 1 : parameter 0 }
function TParser.BuildParameterInitializationBlock(Parameters: TFormalParameters): TBlock;
var
  Statements: TStatementList;
  I: LongInt;
  Pair: TDeclarationPair;
  Each: TFormalParameter;
  Condition: TExpression;
begin
  Statements.Clear;
  for I := 0 to Parameters.Params.Count - 1 do
  begin
    Each := Parameters.Params[I];
    Pair.Pattern := Each.Pattern;
    Pair.ValuePosition := kNoSourcePosition;
    Pair.Initializer := TVariableProxy.Create(Parameters.Scope.Parameters[I]);
    if Each.Initializer <> nil then
    begin
      Condition := TCompareOperation.Create(TToken.kEqStrict,
        TVariableProxy.Create(Parameters.Scope.Parameters[I]), FNodes.NewUndefinedLiteral(kNoSourcePosition),
        kNoSourcePosition);
      Pair.Initializer := TConditional.Create(Condition, Each.Initializer, Pair.Initializer, kNoSourcePosition);
    end;
    InitializeVariables(Statements, Pair);
  end;
  Result := TBlock.CreateForParameters(Statements);
end;

(* function f(a = 1) { var a; }  gives the inner a the value of the outer one *)
procedure TParser.InsertShadowingVarBindingInitializers(InnerBlock: TBlock);
type
  TBinding = record
    Variable, Parameter: TVariable;
  end;
var
  InnerScope, SavedScope: TScope;
  I, K: LongInt;
  Each: TDeclaration;
  Functions: TZoneList<TVariable>;
  Bindings: TZoneList<TBinding>;
  Binding: TBinding;
  Target: TVariableProxy;
  IsFunction: Boolean;
begin
  InnerScope := InnerBlock.Scope;
  Functions.Clear;
  Bindings.Clear;
  { the variables of the body with the names of parameters }
  for I := 0 to InnerScope.Declarations.Count - 1 do
  begin
    Each := InnerScope.Declarations[I];
    if Each.NodeType <> TNodeType.kVariableDeclaration then
      { a function has its value from the beginning }
      Functions.Add(Each.Variable)
    else if Each.Variable.Mode = TVariableMode.kVar then
    begin
      Binding.Variable := Each.Variable;
      Binding.Parameter := InnerScope.OuterScope.LookupLocal(Each.Variable.Name);
      if Binding.Parameter <> nil then
        Bindings.Add(Binding);
    end;
  end;
  SavedScope := FScope;
  FScope := InnerScope;
  { a = a, but the right one is the parameter }
  for I := 0 to Bindings.Count - 1 do
  begin
    IsFunction := False;
    for K := 0 to Functions.Count - 1 do
      if Functions[K] = Bindings[I].Variable then
        IsFunction := True;
    { a function comes first, whatever the parameter was }
    if IsFunction then
      Continue;
    Target := NewUnresolved(Bindings[I].Variable.Name, Position);
    InnerBlock.Statements.InsertAt(0, TExpressionStatement.Create(FNodes.NewAssignment(TToken.kAssign, Target,
      TVariableProxy.Create(Bindings[I].Parameter), kNoSourcePosition), kNoSourcePosition));
  end;
  FScope := SavedScope;
end;

{ --- bodies --- }

{ functions within get new numbers, one higher than before }
procedure TParser.Reindex(Expression: TExpression);
var
  Visitor: TAstFunctionLiteralIdReindexer;
begin
  Visitor := TAstFunctionLiteralIdReindexer.Create(FStackLimit, 1);
  Visitor.Visit(Expression);
  if Visitor.HasStackOverflow then
    SetStackOverflow;
  Visitor.Free;
end;

{ only gives the name the form that it needs }
function TParser.NewFunctionLiteral(Name: TAstRawString; Scope: TDeclarationScope; const Body: TStatementList;
  ExpectedPropertyCount, ParameterCount, FunctionLength: LongInt; HasDuplicateParameters: Boolean;
  SyntaxKind: TFunctionSyntaxKind; IsEager: Boolean; APosition: LongInt; HasBraces: Boolean; Id: LongInt):
  TFunctionLiteral;
var
  ConsName: TAstConsString;
begin
  ConsName := nil;
  if Name <> nil then
    ConsName := FStrings.NewConsString(Name);
  Result := TFunctionLiteral.Create(ConsName, FStrings, Scope, Body, ExpectedPropertyCount, ParameterCount,
    FunctionLength, SyntaxKind, HasDuplicateParameters, IsEager, APosition, HasBraces, Id);
end;

{ a generator stops before the first statement, but after its parameters have their values }
function TParser.BuildInitialYield: TExpression;
begin
  Inc(FFunctionState.SuspendCount);
  Result := FNodes.NewYield(TVariableProxy.Create(FFunctionState.Scope.GeneratorObjectVariable),
    FScope.StartPosition, TOnAbruptResume.kOnExceptionThrow);
end;

{ return, with all that it means in async functions and generators }
function TParser.BuildReturnStatement(Expression: TExpression; Start, Stop: LongInt): TStatement;
begin
  if Expression = nil then
    Expression := FNodes.NewUndefinedLiteral(kNoSourcePosition)
  { return in an async generator waits for the value }
  else if IsAsyncGeneratorFunction(FFunctionState.Kind) then
  begin
    Expression := FNodes.NewAwait(Expression, kNoSourcePosition);
    Inc(FFunctionState.SuspendCount);
  end;
  if IsAsync then
    Result := TReturnStatement.Create(Expression, TReturnType.kAsyncReturn, Start, Stop)
  else
    Result := TReturnStatement.Create(Expression, TReturnType.kNormal, Start, Stop);
end;

{ what is in the braces, or behind => }
procedure TParser.ParseFunctionBody(out Body: TStatementList; Name: TAstRawString; Parameters: TFormalParameters;
  Kind: TFunctionKind; SyntaxKind: TFunctionSyntaxKind; IsExpression: Boolean);
var
  FunctionScope, InnerScope: TDeclarationScope;
  SavedScope: TScope;
  InnerBody: TStatementList;
  InnerBlock: TBlock;
  Expression: TExpression;
  ClosingToken: TToken;
  Within: TExpressionScope;
  AllowDuplicates: Boolean;
  Conflict: TAstRawString;
begin
  Body.Clear;
  CheckStackOverflow;
  { the object of the generator is kept in a variable }
  if IsResumableFunction(Kind) then
    PrepareGeneratorVariables;
  FunctionScope := Parameters.Scope;
  InnerScope := FunctionScope;
  { with patterns and values to begin with the body has a scope of its own, as what is in the parameters may not see
    its variables }
  if not Parameters.IsSimple then
  begin
    if HasError then
      Exit;
    { first the values of the parameters }
    Body.Add(BuildParameterInitializationBlock(Parameters));
    if HasError then
      Exit;
    InnerScope := NewVarBlockScope;
    InnerScope.StartPosition := Position;
  end;

  InnerBody.Clear;
  SavedScope := FScope;
  FScope := InnerScope;
  { a => value }
  if IsExpression then
  begin
    Expression := ParseAssignmentExpression;
    InnerBody.Add(BuildReturnStatement(Expression, Expression.Position));
  end
  else
  begin
    ClosingToken := TToken.kRightBrace;
    { what is wrapped ends with the text }
    if SyntaxKind = TFunctionSyntaxKind.kWrapped then
      ClosingToken := TToken.kEos;
    if IsGeneratorFunction(Kind) then
    begin
      InnerBody.Add(TExpressionStatement.Create(BuildInitialYield, kNoSourcePosition));
      ParseStatementList(InnerBody, TToken.kRightBrace);
    end
    else
    begin
      ParseStatementList(InnerBody, ClosingToken);
      if IsAsyncFunction(Kind) then
        InnerScope.EndPosition := EndPosition;
    end;
    if IsDerivedConstructor(Kind) then
    begin
      { it returns this }
      Within.EnterExpression(Self);
      UseThis;
      Within.ValidateExpression;
      Within.Leave;
    end;
    Expect(ClosingToken);
  end;
  FScope := SavedScope;

  FScope.EndPosition := EndPosition;
  AllowDuplicates := False;
  { let a and var a }
  CheckConflictingVarDeclarations(InnerScope);
  if Parameters.IsSimple then
  begin
    { functions in blocks are seen in all of the function, as they always were
      in old code }
    if FunctionScope.LanguageMode = TLanguageMode.kSloppy then
    begin
      InsertSloppyBlockFunctionVarBindings(FunctionScope);
      AllowDuplicates := not IsConciseMethod(Kind);
    end;
  end
  { the body has its own scope }
  else
  begin
    FunctionScope.LanguageMode := InnerScope.LanguageMode;
    if InnerScope.LanguageMode = TLanguageMode.kSloppy then
      InsertSloppyBlockFunctionVarBindings(InnerScope);
    InnerScope.EndPosition := EndPosition;
    { it needs one, so it becomes a block }
    if InnerScope.FinalizeBlockScope <> nil then
    begin
      InnerBlock := TBlock.Create(True, InnerBody);
      InnerBody.Clear;
      InnerBody.Add(InnerBlock);
      InnerBlock.Scope := InnerScope;
      Conflict := InnerScope.FindVariableDeclaredIn(FunctionScope, TVariableMode.kAwaitUsing);
      if Conflict <> nil then
        ReportVarRedeclarationIn(Conflict, InnerScope);
      { a var arguments in the body begins with this one }
      if not IsArrowFunction(Kind) then
        FunctionScope.DeclareArguments(FStrings);
      InsertShadowingVarBindingInitializers(InnerBlock);
    end;
  end;
  { it is known by now if the body has said "use strict" }
  ValidateFormalParameters(LanguageMode, Parameters, AllowDuplicates);
  if not IsArrowFunction(Kind) then
    { after all others, as these may be called arguments too }
    FunctionScope.DeclareArguments(FStrings);
  { the name of a function expression is only seen within, unless something else
    is called like that }
  if (SyntaxKind = TFunctionSyntaxKind.kNamedExpression) and (FunctionScope.LookupLocal(Name) = nil) then
    FunctionScope.DeclareFunctionVar(Name);
  Body.AddAll(InnerBody);
end;

{ parameters and body }
procedure TParser.ParseFunction(out Body: TStatementList; Name: TAstRawString; Kind: TFunctionKind;
  SyntaxKind: TFunctionSyntaxKind; Scope: TDeclarationScope; out State: TFunctionState;
  out Parameters: TFormalParameters);
var
  SavedExpressionScope: PExpressionScope;
  Within: TExpressionScope;
  SavedAcceptIn: Boolean;
  ExpectedEnd, I: LongInt;

  { False if there is an error after which nothing else is to be looked at }
  function ParseHead: Boolean;
  var
    I: LongInt;
  begin
    { the parameters came from the program and not from the text }
    if SyntaxKind = TFunctionSyntaxKind.kWrapped then
    begin
      for I := 0 to Length(FInfo.WrappedArguments) - 1 do
        AddFormalParameter(Parameters, ExpressionFromIdentifier(FStrings.GetString(FInfo.WrappedArguments[I]),
          kNoSourcePosition), nil, kNoSourcePosition, False);
      DeclareFormalParameters(Parameters);
      Exit(True);
    end;
    ParseFormalParameterList(Parameters);
    if ExpectedEnd <> kNoSourcePosition then
    begin
      { new Function('/*', '*/)') }
      if PeekPosition < ExpectedEnd then
        ReportMessageAt(TScriptLocation.Create(PeekPosition, PeekPosition + 1),
          TMessageTemplate.kArgStringTerminatesParametersEarly)
      else if PeekPosition > ExpectedEnd then
        ReportMessageAt(TScriptLocation.Create(ExpectedEnd - 2, ExpectedEnd),
          TMessageTemplate.kUnexpectedEndOfArgString);
      if PeekPosition <> ExpectedEnd then
        Exit(False);
    end;
    Expect(TToken.kRightParen);
    { of getters and setters }
    CheckArityRestrictions(Parameters.Arity, Kind, Parameters.HasRest, Scope.StartPosition, EndPosition);
    Expect(TToken.kLeftBrace);
    Result := True;
  end;

begin
  Body.Clear;
  { nothing that is read within concerns the expression around }
  SavedExpressionScope := FExpressionScope;
  FExpressionScope := nil;
  EnterFunction(State, Scope);
  ExpectedEnd := FParametersEndPosition;
  FParametersEndPosition := kNoSourcePosition;
  Parameters := TFormalParameters.Create(Scope);
  Within.EnterParameters(Self);
  if ParseHead then
  begin
    Parameters.DuplicateLocation := Within.DeclarationError.Location;
    Within.Leave;
    SavedAcceptIn := FAcceptIn;
    FAcceptIn := True;
    ParseFunctionBody(Body, Name, Parameters, Kind, SyntaxKind, False);
    FAcceptIn := SavedAcceptIn;
  end
  else
    Within.Leave;
  LeaveFunction(State);
  FExpressionScope := SavedExpressionScope;
end;

{ any function but an arrow function }
function TParser.ParseFunctionLiteral(Name: TAstRawString; const NameLocation: TScriptLocation;
  NameValidity: TFunctionNameValidity; Kind: TFunctionKind; FunctionTokenPosition: LongInt;
  SyntaxKind: TFunctionSyntaxKind; Mode: TLanguageMode): TFunctionLiteral;
var
  Start, Id: LongInt;
  IsNameInferred, IsWrapped, IsEager: Boolean;
  Scope: TDeclarationScope;
  Body: TStatementList;
  State: TFunctionState;
  Parameters: TFormalParameters;
begin
  IsWrapped := SyntaxKind = TFunctionSyntaxKind.kWrapped;
  Start := FunctionTokenPosition;
  if Start = kNoSourcePosition then
    Start := PeekPosition;
  { without a name it gets one from where it is assigned to, but only for messages }
  IsNameInferred := Name = nil;
  if IsNameInferred then
    Name := FStrings[TAstString.kEmptyString];
  { will it be called soon? Then it is best compiled at once }
  IsEager := FFunctionState.NextFunctionIsLikelyCalled or IsWrapped or
    (FParametersEndPosition <> kNoSourcePosition) or FInfo.IsEager;
  Id := GetNextInfoId;
  Scope := NewFunctionScope(Kind);
  Scope.LanguageMode := Mode;
  if SyntaxKind = TFunctionSyntaxKind.kDeclaration then
    Scope.IsHoistedInContext := not FInfo.IsReparse or FInfo.IsHoistedInContext;
  Scope.IsWrappedFunction := IsWrapped;
  Scope.ScopeName := Name;
  { it must have parameters }
  if not IsWrapped and not Check(TToken.kLeftParen) then
  begin
    ReportUnexpectedToken(Next);
    { something that is never used, as there is an error }
    Body.Clear;
    Exit(NewFunctionLiteral(Name, Scope, Body, 0, 0, 0, False, SyntaxKind, False, Start, True, Id));
  end;
  Scope.StartPosition := Position;
  ParseFunction(Body, Name, Kind, SyntaxKind, Scope, State, Parameters);
  { the body may have said "use strict" }
  Mode := Scope.LanguageMode;
  CheckFunctionName(Mode, Name, NameValidity, NameLocation);
  if Mode = TLanguageMode.kStrict then
    CheckStrictOctalLiteral(Scope.StartPosition, Scope.EndPosition);
  Result := NewFunctionLiteral(Name, Scope, Body, State.ExpectedPropertyCount, Parameters.Count,
    Parameters.FunctionLength, Parameters.HasDuplicate, SyntaxKind, IsEager, Start, True, Id);
  Result.FunctionTokenPosition := FunctionTokenPosition;
  Result.SuspendCount := State.SuspendCount;
  { a name for messages is found later }
  if IsNameInferred then
    FNames.AddFunction(Result);
end;

{ from => on }
function TParser.ParseArrowFunctionLiteral(Parameters: TFormalParameters; Id: LongInt;
  CouldBeImmediatelyInvoked: Boolean): TFunctionLiteral;
var
  Scope: TDeclarationScope;
  Body: TStatementList;
  State: TFunctionState;
  SavedExpressionScope: PExpressionScope;
  SavedAcceptIn, HasBraces: Boolean;
begin
  Scope := Parameters.Scope;
  Body.Clear;
  if FScanner.HasLineTerminatorBeforeNext then
  begin
    { no new line before => }
    ReportUnexpectedTokenAt(FScanner.Following.Location, TToken.kArrow);
    Exit(NewFunctionLiteral(nil, Scope, Body, 0, 0, 0, False, TFunctionSyntaxKind.kAnonymousExpression, False,
      Scope.StartPosition, True, Id));
  end;
  EnterFunction(State, Scope);
  Consume(TToken.kArrow);
  SavedExpressionScope := FExpressionScope;
  FExpressionScope := nil;
  SavedAcceptIn := FAcceptIn;
  { without braces it is one expression }
  HasBraces := Check(TToken.kLeftBrace);
  if HasBraces then
    FAcceptIn := True;
  ParseFunctionBody(Body, nil, Parameters, Scope.FunctionKind, TFunctionSyntaxKind.kAnonymousExpression,
    not HasBraces);
  FAcceptIn := SavedAcceptIn;
  FExpressionScope := SavedExpressionScope;
  Scope.EndPosition := EndPosition;
  if IsStrict then
    CheckStrictOctalLiteral(Scope.StartPosition, EndPosition);
  LeaveFunction(State);
  Result := NewFunctionLiteral(FStrings[TAstString.kEmptyString], Scope, Body, State.ExpectedPropertyCount,
    Parameters.Count, Parameters.FunctionLength, False, TFunctionSyntaxKind.kAnonymousExpression,
    CouldBeImmediatelyInvoked or FInfo.IsEager, Scope.StartPosition, HasBraces, Id);
  Result.SuspendCount := State.SuspendCount;
  Result.FunctionTokenPosition := Scope.StartPosition;
  FNames.AddFunction(Result);
end;

{ which kind it is, by * and async }
function FunctionKindFor(Flags: TParseFunctionFlags): TFunctionKind;
const
  kKinds: array[Boolean, Boolean] of TFunctionKind = (
    (TFunctionKind.kNormalFunction, TFunctionKind.kAsyncFunction),
    (TFunctionKind.kGeneratorFunction, TFunctionKind.kAsyncGeneratorFunction));
begin
  Result := kKinds[TParseFunctionFlag.kIsGenerator in Flags, TParseFunctionFlag.kIsAsync in Flags];
end;

{ function where a value is expected }
function TParser.ParseFunctionExpression: TExpression;
var
  Start: LongInt;
  Kind: TFunctionKind;
  Name: TAstRawString;
  Validity: TFunctionNameValidity;
  NameLocation: TScriptLocation;
  SyntaxKind: TFunctionSyntaxKind;
begin
  Consume(TToken.kFunction);
  Start := Position;
  Kind := TFunctionKind.kNormalFunction;
  { function* }
  if Check(TToken.kMul) then
    Kind := TFunctionKind.kGeneratorFunction;
  Name := nil;
  Validity := TFunctionNameValidity.kFunctionNameValidityUnknown;
  if IsStrictReservedWord(Peek) then
    Validity := TFunctionNameValidity.kFunctionNameIsStrictReserved;
  NameLocation := TScriptLocation.Invalid;
  SyntaxKind := TFunctionSyntaxKind.kAnonymousExpression;
  if FParametersEndPosition <> kNoSourcePosition then
    { new Function(...) gives it the name anonymous, but not for itself }
    Consume(TToken.kIdentifier)
  else if PeekAnyIdentifier then
  begin
    Name := ParseIdentifier(Kind);
    NameLocation := FScanner.Current.Location;
    SyntaxKind := TFunctionSyntaxKind.kNamedExpression;
  end;
  Result := ParseFunctionLiteral(Name, NameLocation, Validity, Kind, Start, SyntaxKind, LanguageMode);
end;

{ async function where a value is expected }
function TParser.ParseAsyncFunctionLiteral: TExpression;
var
  Start: LongInt;
  Name: TAstRawString;
  SyntaxKind: TFunctionSyntaxKind;
  Flags: TParseFunctionFlags;
  Validity: TFunctionNameValidity;
begin
  { async function... }
  if FScanner.Current.ContainsEscapes then
    ReportUnexpectedToken(TToken.kEscapedKeyword);
  Start := Position;
  Consume(TToken.kFunction);
  Name := nil;
  SyntaxKind := TFunctionSyntaxKind.kAnonymousExpression;
  Flags := [TParseFunctionFlag.kIsAsync];
  if Check(TToken.kMul) then
    Include(Flags, TParseFunctionFlag.kIsGenerator);
  Validity := TFunctionNameValidity.kFunctionNameValidityUnknown;
  if IsStrictReservedWord(Peek) then
    Validity := TFunctionNameValidity.kFunctionNameIsStrictReserved;
  if FParametersEndPosition <> kNoSourcePosition then
    Consume(TToken.kIdentifier)
  else if PeekAnyIdentifier then
  begin
    SyntaxKind := TFunctionSyntaxKind.kNamedExpression;
    Name := ParseIdentifier(FunctionKindFor(Flags));
  end;
  Result := ParseFunctionLiteral(Name, FScanner.Current.Location, Validity, FunctionKindFor(Flags), Start,
    SyntaxKind, LanguageMode);
end;

(* constructor(){} or constructor(...args) { super(...args) } *)
function TParser.DefaultConstructor(Name: TAstRawString; CallsSuper: Boolean; APosition: LongInt): TFunctionLiteral;
var
  Kind: TFunctionKind;
  Scope: TDeclarationScope;
  State: TFunctionState;
  Body: TStatementList;
begin
  Kind := TFunctionKind.kDefaultBaseConstructor;
  if CallsSuper then
    Kind := TFunctionKind.kDefaultDerivedConstructor;
  Scope := NewFunctionScope(Kind);
  Scope.LanguageMode := TLanguageMode.kStrict;
  Scope.StartPosition := APosition;
  Scope.EndPosition := APosition;
  Body.Clear;
  EnterFunction(State, Scope);
  { the one call is made without an array for the arguments }
  if CallsSuper then
    Body.Add(TReturnStatement.Create(TSuperCallForwardArgs.Create(NewSuperCallReference(APosition), APosition),
      TReturnType.kNormal, APosition));
  LeaveFunction(State);
  Result := NewFunctionLiteral(Name, Scope, Body, 0, 0, 0, False, TFunctionSyntaxKind.kAnonymousExpression,
    FInfo.IsEager, APosition, True, GetNextInfoId);
end;
