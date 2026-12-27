{ TParser: expressions }

{ --- small ones --- }

function TParser.ExpressionFromIdentifier(Name: TAstRawString; Start: LongInt; InferName: Boolean): TVariableProxy;
begin
  if InferName then
    FNames.PushVariableName(Name);
  Result := FExpressionScope.NewVariable(Name, Start);
end;

function TParser.ExpressionFromLiteral(Token: TToken; Start: LongInt): TExpression;
begin
  case Token of
    TToken.kNullLiteral: Result := TLiteral.CreateOddball(TLiteralType.kNull, Start);
    TToken.kTrueLiteral: Result := TLiteral.CreateBoolean(True, Start);
    TToken.kFalseLiteral: Result := TLiteral.CreateBoolean(False, Start);
    TToken.kSmi: Result := TLiteral.CreateSmi(FScanner.Current.SmiValue, Start);
    TToken.kNumber: Result := FNodes.NewNumberLiteral(FScanner.DoubleValue, Start);
    TToken.kBigInt: Result := TLiteral.CreateBigInt(FStrings.GetString(FScanner.BigIntLiteral), Start);
    TToken.kString: Result := TLiteral.CreateString(GetSymbol, Start);
  else
    Result := FNodes.FailureExpression;
  end;
end;

function TParser.ExpressionListToExpression(const List: TExpressionList): TExpression;
var
  I: LongInt;
begin
  Result := List[0];
  if List.Count = 1 then
    Exit;
  if List.Count = 2 then
    Exit(TBinaryOperation.Create(TToken.kComma, Result, List[1], List[1].Position));
  Result := TNaryOperation.Create(TToken.kComma, Result);
  for I := 1 to List.Count - 1 do
    TNaryOperation(Result).AddSubsequent(List[I], List[I].Position);
end;

function TParser.NewThrowReferenceError(Message: TMessageTemplate; Start: LongInt): TExpression;
var
  Arguments: TExpressionList;
begin
  Arguments.Clear;
  Arguments.Add(TLiteral.CreateSmi(Ord(Message), Start));
  Arguments.Add(TLiteral.CreateString(FStrings[TAstString.kEmptyString], Start));
  Result := TThrow.Create(TCallRuntime.Create(TRuntimeFunctionId.kNewReferenceError, Arguments, Start), Start);
end;

function TParser.RewriteInvalidReferenceExpression(Expression: TExpression; Start, Stop: LongInt;
  Message: TMessageTemplate; EarlyError: Boolean): TExpression;
var
  Location: TScriptLocation;
begin
  Location := TScriptLocation.Create(Start, Stop);
  if IsIdentifier(Expression) then
    ReportMessageAt(Location, TMessageTemplate.kStrictEvalArguments)
  else if not EarlyError and (Expression.NodeType = TNodeType.kCall) and not TCall(Expression).IsTaggedTemplate then
  begin
    { f() = 1 is only an error when it runs, as there are pages with that. It becomes f()[throw ReferenceError] }
    FExpressionScope.RecordPatternError(Location, TMessageTemplate.kInvalidDestructuringTarget);
    Exit(TProperty.Create(Expression, NewThrowReferenceError(Message, Start), Start));
  end
  else
    ReportMessageAt(Location, Message);
  Result := FNodes.FailureExpression;
end;

function VerifyFlags(Flags: TRegExpFlags): Boolean;
begin
  Result := not ((TRegExpFlag.kUnicode in Flags) and (TRegExpFlag.kUnicodeSets in Flags));
end;

{ the tree that it makes is thrown away: it is only about the error }
function VerifySyntax(Pattern: TAstRawString; Flags: TRegExpFlags): TRegExpError;
var
  Zone, Before: TZone;
  Data: TRegExpCompileData;
begin
  Before := ActiveZone;
  Zone := TZone.Create;
  ActiveZone := Zone;
  Result := TRegExpError.kNone;
  if not ParseRegExp(Pattern.Chars, Pattern.Length, False, Flags, Data) then
    Result := Data.Error;
  ActiveZone := Before;
  Zone.Free;
end;

function TParser.ParseRegExpLiteral: TExpression;
var
  Start: LongInt;
  Pattern: TAstRawString;
  Flags: TRegExpFlags;
  Flag: TRegExpFlag;
  Letters: UnicodeString;
  Error: TRegExpError;
begin
  Start := PeekPosition;
  if not FScanner.ScanRegExpPattern then
  begin
    Next;
    ReportMessage(TMessageTemplate.kUnterminatedRegExp);
    Exit(FNodes.FailureExpression);
  end;
  Pattern := FScanner.NextSymbol(FStrings);
  if not FScanner.ScanRegExpFlags(Flags) or not VerifyFlags(Flags) then
  begin
    Next;
    ReportMessage(TMessageTemplate.kMalformedRegExpFlags);
    Exit(FNodes.FailureExpression);
  end;
  Next;
  Error := VerifySyntax(Pattern, Flags);
  if Error <> TRegExpError.kNone then
  begin
    if Error = TRegExpError.kStackOverflow then
      SetStackOverflow;
    Letters := '';
    for Flag in Flags do
      Letters := Letters + WideChar(kRegExpFlagLetters[Flag]);
    FErrors.ReportMessageAt(FScanner.Current.Location.Start, FScanner.Current.Location.Stop,
      TMessageTemplate.kMalformedRegExp, Pattern.Text, Letters, UnicodeString(kRegExpErrorStrings[Error]));
    FScanner.SetParserError;
    Exit(FNodes.FailureExpression);
  end;
  Result := TRegExpLiteral.Create(Pattern, Flags, Start);
end;

function TParser.ParseBindingPattern: TExpression;
var
  Start: LongInt;
  Token: TToken;
  Name: TAstRawString;
begin
  Start := PeekPosition;
  Token := Peek;
  if IsAnyIdentifier(Token) then
  begin
    Name := ParseAndClassifyIdentifier(Next);
    if IsStrict and IsEvalOrArguments(Name) then
    begin
      ReportMessage(TMessageTemplate.kStrictEvalArguments);
      Exit(FNodes.FailureExpression);
    end;
    Exit(ExpressionFromIdentifier(Name, Start));
  end;
  CheckStackOverflow;
  if Token = TToken.kLeftBracket then
    Result := ParseArrayLiteral
  else if Token = TToken.kLeftBrace then
    Result := ParseObjectLiteral
  else
  begin
    ReportUnexpectedToken(Next);
    Result := FNodes.FailureExpression;
  end;
end;

{ --- primary expressions --- }

function TParser.ParsePrimaryExpression: TExpression;
var
  Start: LongInt;
  Token: TToken;
  Kind: TFunctionKind;
  Head: TExpressionScope;
  Name: TAstRawString;
begin
  CheckStackOverflow;
  Start := PeekPosition;
  Token := Peek;
  if IsAnyIdentifier(Token) then
  begin
    Consume(Token);
    Kind := TFunctionKind.kArrowFunction;
    if (Token = TToken.kAsync) and not FScanner.HasLineTerminatorBeforeNext and
      not FScanner.Current.ContainsEscapes then
    begin
      if Peek = TToken.kFunction then
        Exit(ParseAsyncFunctionLiteral);
      if PeekAnyIdentifier and (PeekAhead = TToken.kArrow) then
      begin
        { async x => ... }
        Token := Next;
        Start := Position;
        Kind := TFunctionKind.kAsyncArrowFunction;
      end;
    end;
    if Peek <> TToken.kArrow then
      Exit(ExpressionFromIdentifier(ParseAndClassifyIdentifier(Token), Start));
    Head.EnterArrowHead(Self, Kind, PeekNextInfoId);
    Name := ParseAndClassifyIdentifier(Token);
    ClassifyParameter(Name, Start, EndPosition);
    Result := ExpressionFromIdentifier(Name, Start, False);
    Head.SetInitializers(0, PeekPosition);
    FNextArrowFunction.Scope := Head.ValidateAndCreateScope;
    FNextArrowFunction.FunctionLiteralId := Head.FunctionLiteralId;
    FNextArrowFunction.CouldBeImmediatelyInvoked := FPositionAfterOpenParenthesis = Start;
    Head.Leave;
    Exit;
  end;
  if IsLiteral(Token) then
    Exit(ExpressionFromLiteral(Next, Start));
  case Token of
    TToken.kNew:
      Exit(ParseMemberWithNewExpression);
    TToken.kThis:
      begin
        Consume(TToken.kThis);
        UseThis;
        if Peek in [TToken.kPeriod, TToken.kQuestionPeriod] then
          Exit(FNodes.ThisExpression);
        Exit(TThisExpression.Create(Start));
      end;
    TToken.kAssignDiv, TToken.kDiv:
      Exit(ParseRegExpLiteral);
    TToken.kFunction:
      Exit(ParseFunctionExpression);
    TToken.kSuper:
      Exit(ParseSuperExpression);
    TToken.kImport:
      Exit(ParseImportExpressions);
    TToken.kLeftBracket:
      Exit(ParseArrayLiteral);
    TToken.kLeftBrace:
      Exit(ParseObjectLiteral);
    TToken.kLeftParen:
      Exit(ParseParenthesized(Start));
    TToken.kClass:
      Exit(ParseClassExpression);
    TToken.kTemplateSpan, TToken.kTemplateTail:
      Exit(ParseTemplateLiteral(nil, Start, False));
    TToken.kMod:
      if FInfo.AllowNativesSyntax then
        Exit(ParseV8Intrinsic);
  else
  end;
  ReportUnexpectedToken(Next);
  Result := FNodes.FailureExpression;
end;

function TParser.ParseParenthesized(Start: LongInt): TExpression;
var
  Head: TExpressionScope;
  Snapshot: TScopeSnapshot;
  CouldBeImmediatelyInvoked: Boolean;
begin
  Consume(TToken.kLeftParen);
  CouldBeImmediatelyInvoked := FPositionAfterOpenParenthesis = Start;
  if Check(TToken.kRightParen) then
  begin
    { () =>  without the => is an error }
    FNextArrowFunction.StrictParameterError.Clear;
    if Peek <> TToken.kArrow then
      ReportUnexpectedToken(TToken.kRightParen);
    FNextArrowFunction.Scope := NewFunctionScope(TFunctionKind.kArrowFunction);
    FNextArrowFunction.FunctionLiteralId := PeekNextInfoId;
    FNextArrowFunction.CouldBeImmediatelyInvoked := CouldBeImmediatelyInvoked;
    Exit(TEmptyParentheses.Create(Start));
  end;
  Snapshot.Start(FScope);
  Head.EnterArrowHead(Self, TFunctionKind.kArrowFunction, PeekNextInfoId);
  { (function... is likely to be called at once }
  FPositionAfterOpenParenthesis := PeekPosition;
  if (Peek = TToken.kFunction) or (Peek = TToken.kAsync) and (PeekAhead = TToken.kFunction) then
    FFunctionState.NextFunctionIsLikelyCalled := True;
  Result := ParseExpressionCoverGrammarWithIn;
  Result.MarkParenthesized;
  Expect(TToken.kRightParen);
  if Peek = TToken.kArrow then
  begin
    FNextArrowFunction.Scope := Head.ValidateAndCreateScope;
    FNextArrowFunction.FunctionLiteralId := Head.FunctionLiteralId;
    FNextArrowFunction.CouldBeImmediatelyInvoked := CouldBeImmediatelyInvoked;
    Snapshot.Reparent(FNextArrowFunction.Scope);
  end
  else
    Head.ValidateNoArrowHead;
  Head.Leave;
  Snapshot.Finish;
end;

function TParser.ParseExpression: TExpression;
var
  Within: TExpressionScope;
begin
  Within.EnterExpression(Self);
  Result := ParseExpressionCoverGrammarWithIn;
  Within.ValidateExpression;
  Within.Leave;
end;

function TParser.ParseAssignmentExpression: TExpression;
var
  Within: TExpressionScope;
begin
  Within.EnterExpression(Self);
  Result := ParseAssignmentExpressionCoverGrammar;
  Within.ValidateExpression;
  Within.Leave;
end;

function TParser.ParseConditionalChainAssignmentExpression: TExpression;
var
  Within: TExpressionScope;
begin
  Within.EnterExpression(Self);
  Result := ParseConditionalChainAssignmentExpressionCoverGrammar;
  Within.ValidateExpression;
  Within.Leave;
end;

function TParser.ParseAssignmentExpressionWithIn(AcceptIn: Boolean): TExpression;
var
  Saved: Boolean;
begin
  Saved := FAcceptIn;
  FAcceptIn := AcceptIn;
  Result := ParseAssignmentExpression;
  FAcceptIn := Saved;
end;

function TParser.ParseExpressionCoverGrammarWithIn: TExpression;
var
  Saved: Boolean;
begin
  Saved := FAcceptIn;
  FAcceptIn := True;
  Result := ParseExpressionCoverGrammar;
  FAcceptIn := Saved;
end;

{ --- lists of expressions --- }

function TParser.ParseExpressionCoverGrammar: TExpression;
var
  List: TExpressionList;
  Accumulation: TAccumulationScope;
  VariableIndex, Start: LongInt;
begin
  List.Clear;
  Accumulation.Enter(FExpressionScope);
  VariableIndex := 0;
  while True do
  begin
    if Peek = TToken.kEllipsis then
    begin
      Result := ParseArrowParametersWithRest(List, Accumulation, VariableIndex);
      Accumulation.Leave;
      Exit;
    end;
    Start := PeekPosition;
    Result := ParseAssignmentExpressionCoverGrammar;
    ClassifyArrowParameter(Accumulation, Start, Result);
    List.Add(Result);
    VariableIndex := FExpressionScope.SetInitializers(VariableIndex, PeekPosition);
    if not Check(TToken.kComma) then
      Break;
    { (a, b,) => ... }
    if (Peek = TToken.kRightParen) and (PeekAhead = TToken.kArrow) then
      Break;
    (* !function(){...}(), function(){...}() *)
    if (Peek = TToken.kFunction) and FFunctionState.PreviousFunctionWasLikelyCalled then
      FFunctionState.NextFunctionIsLikelyCalled := True;
  end;
  Accumulation.Leave;
  if List.Count > 1 then
    Result := ExpressionListToExpression(List);
end;

function TParser.ParseArrowParametersWithRest(var List: TExpressionList; var Accumulation: TAccumulationScope;
  SeenVariables: LongInt): TExpression;
var
  Ellipsis: TScriptLocation;
  PatternPosition: LongInt;
  Pattern: TExpression;
begin
  Consume(TToken.kEllipsis);
  Ellipsis := FScanner.Current.Location;
  PatternPosition := PeekPosition;
  Pattern := ParseBindingPattern;
  ClassifyArrowParameter(Accumulation, PatternPosition, Pattern);
  FExpressionScope.RecordNonSimpleParameter;
  Result := FNodes.FailureExpression;
  if Peek = TToken.kAssign then
  begin
    ReportMessage(TMessageTemplate.kRestDefaultInitializer);
    Exit;
  end;
  if Peek = TToken.kComma then
  begin
    ReportMessage(TMessageTemplate.kParamAfterRest);
    Exit;
  end;
  FExpressionScope.SetInitializers(SeenVariables, PeekPosition);
  if (Peek <> TToken.kRightParen) or (PeekAhead <> TToken.kArrow) then
  begin
    ReportUnexpectedTokenAt(Ellipsis, TToken.kEllipsis);
    Exit;
  end;
  List.Add(TSpread.Create(Pattern, Ellipsis.Start, PatternPosition));
  Result := ExpressionListToExpression(List);
end;

procedure TParser.ParseArguments(out Arguments: TExpressionList; out HasSpread: Boolean; MaybeArrow: Boolean);
var
  Accumulation: TAccumulationScope;
  VariableIndex, Start, ExpressionStart: LongInt;
  IsSpread, SavedAcceptIn: Boolean;
  Argument: TExpression;
  Location: TScriptLocation;
begin
  Arguments.Clear;
  HasSpread := False;
  Consume(TToken.kLeftParen);
  Accumulation.Enter(FExpressionScope);
  SavedAcceptIn := FAcceptIn;
  FAcceptIn := True;
  VariableIndex := 0;
  while Peek <> TToken.kRightParen do
  begin
    Start := PeekPosition;
    IsSpread := Check(TToken.kEllipsis);
    ExpressionStart := PeekPosition;
    Argument := ParseAssignmentExpressionCoverGrammar;
    if MaybeArrow then
    begin
      ClassifyArrowParameter(Accumulation, ExpressionStart, Argument);
      if IsSpread then
      begin
        FExpressionScope.RecordNonSimpleParameter;
        if Argument.IsAssignment then
          FExpressionScope.RecordAsyncArrowParametersError(FScanner.Current.Location,
            TMessageTemplate.kRestDefaultInitializer);
        if Peek = TToken.kComma then
          FExpressionScope.RecordAsyncArrowParametersError(FScanner.Following.Location,
            TMessageTemplate.kParamAfterRest);
      end;
    end;
    if IsSpread then
    begin
      HasSpread := True;
      Argument := TSpread.Create(Argument, Start, ExpressionStart);
    end;
    Arguments.Add(Argument);
    VariableIndex := FExpressionScope.SetInitializers(VariableIndex, PeekPosition);
    if not Check(TToken.kComma) then
      Break;
  end;
  FAcceptIn := SavedAcceptIn;
  Accumulation.Leave;
  if Arguments.Count + 1 > kMaxArguments then
  begin
    ReportMessage(TMessageTemplate.kTooManyArguments);
    Exit;
  end;
  Location := FScanner.Current.Location;
  if not Check(TToken.kRightParen) then
    ReportMessageAt(Location, TMessageTemplate.kUnterminatedArgList);
end;

{ --- assignments --- }

function TParser.ParseConditionalChainAssignmentExpressionCoverGrammar: TExpression;
var
  Start, Mark: LongInt;
begin
  Start := PeekPosition;
  if (Peek = TToken.kYield) and IsGenerator then
    Exit(ParseYieldExpression);
  Mark := FNames.Enter;
  Result := ParseLogicalExpression;
  if IsArrowOrAssignmentOp(Peek) and (Peek <> TToken.kConditional) then
    Result := ParseAssignmentExpressionContinuation(Start, Result);
  FNames.Leave(Mark);
end;

function TParser.ParseAssignmentExpressionCoverGrammar: TExpression;
var
  Start, Mark: LongInt;
begin
  Start := PeekPosition;
  if (Peek = TToken.kYield) and IsGenerator then
    Exit(ParseYieldExpression);
  Mark := FNames.Enter;
  Result := ParseConditionalExpression;
  if IsArrowOrAssignmentOp(Peek) then
    Result := ParseAssignmentExpressionContinuation(Start, Result);
  FNames.Leave(Mark);
end;

function TParser.ParseArrowFunctionContinuation(Start: LongInt; Expression: TExpression): TExpression;
var
  Location: TScriptLocation;
  Scope: TDeclarationScope;
  Parameters: TFormalParameters;
  Id, I: LongInt;
  CouldBeImmediatelyInvoked: Boolean;
begin
  Location := LocationFrom(Start);
  if not IsIdentifier(Expression) and not Expression.IsParenthesized then
  begin
    if Expression.Position <> kNoSourcePosition then
      Start := Expression.Position;
    ReportMessageAt(TScriptLocation.Create(Start, Position), TMessageTemplate.kMalformedArrowFunParamList);
    Exit(FNodes.FailureExpression);
  end;
  Scope := FNextArrowFunction.Scope;
  Id := FNextArrowFunction.FunctionLiteralId;
  Scope.StartPosition := Start;
  Parameters := TFormalParameters.Create(Scope);
  Parameters.StrictError := FNextArrowFunction.StrictParameterError;
  Parameters.IsSimple := Scope.HasSimpleParameters;
  CouldBeImmediatelyInvoked := FNextArrowFunction.CouldBeImmediatelyInvoked;
  FNextArrowFunction.Reset;
  DeclareArrowFunctionFormalParameters(Parameters, Expression, Location);
  if Id <> GetNextInfoId then
    { the functions in the parameters were counted before this one, but come behind it }
    for I := 0 to Parameters.Params.Count - 1 do
    begin
      Reindex(Parameters.Params[I].Pattern);
      if Parameters.Params[I].Initializer <> nil then
        Reindex(Parameters.Params[I].Initializer);
    end;
  Result := ParseArrowFunctionLiteral(Parameters, Id, CouldBeImmediatelyInvoked);
end;

function TParser.ParseAssignmentExpressionContinuation(Start: LongInt; Expression: TExpression): TExpression;
var
  Op: TToken;
  OpPosition: LongInt;
  Location: TScriptLocation;
  Right: TExpression;
begin
  Op := Peek;
  if Op = TToken.kArrow then
    Exit(ParseArrowFunctionContinuation(Start, Expression));
  Location := LocationFrom(Start);
  if IsAssignableIdentifier(Expression) then
  begin
    if Expression.IsParenthesized then
      FExpressionScope.RecordDeclarationError(Location, TMessageTemplate.kInvalidDestructuringTarget);
    FExpressionScope.MarkIdentifierAsAssigned;
  end
  else if Expression.IsProperty then
  begin
    FExpressionScope.RecordDeclarationError(Location, TMessageTemplate.kInvalidPropertyBindingPattern);
    FExpressionScope.ValidateAsExpression;
  end
  else if Expression.IsPattern and (Op = TToken.kAssign) then
  begin
    if Expression.IsParenthesized then
      if FExpressionScope.IsCertainlyDeclaration then
        ReportMessageAt(Location, TMessageTemplate.kInvalidDestructuringTarget)
      else
        (* ({a}) = 1 *)
        ReportMessageAt(Location, TMessageTemplate.kInvalidLhsInAssignment);
    FExpressionScope.ValidateAsPattern(Expression, Start, Location.Stop);
  end
  else
    Expression := RewriteInvalidReferenceExpression(Expression, Start, Location.Stop,
      TMessageTemplate.kInvalidLhsInAssignment, IsLogicalAssignmentOp(Op));
  Consume(Op);
  OpPosition := Position;
  Right := ParseAssignmentExpression;
  if (Op = TToken.kAssign) or IsLogicalAssignmentOp(Op) then
  begin
    if Expression.IsProperty and Right.IsFunctionLiteral then
      TFunctionLiteral(Right).Pretenure := True;
    (* a = function(){...}() gives what is returned, not the function *)
    if Right.NodeType in [TNodeType.kCall, TNodeType.kCallNew] then
      FNames.RemoveLastFunction
    else
      FNames.Infer;
    SetFunctionNameFromIdentifier(Right, Expression);
  end
  else
    FNames.RemoveLastFunction;
  if Op = TToken.kAssign then
  begin
    if Expression.IsProperty and (TProperty(Expression).Obj.NodeType = TNodeType.kThisExpression) then
      Inc(FFunctionState.ExpectedPropertyCount);
  end
  else
    FExpressionScope.RecordPatternError(LocationFrom(Start), TMessageTemplate.kInvalidDestructuringTarget);
  Result := FNodes.NewAssignment(Op, Expression, Right, OpPosition);
end;

function TParser.ParseYieldExpression: TExpression;
var
  Start: LongInt;
  Expression: TExpression;
  IsDelegating: Boolean;
begin
  Start := PeekPosition;
  FExpressionScope.RecordParameterInitializerError(FScanner.Following.Location, TMessageTemplate.kYieldInParameter);
  Consume(TToken.kYield);
  if FScanner.Current.ContainsEscapes then
    ReportUnexpectedToken(TToken.kEscapedKeyword);
  CheckStackOverflow;
  Expression := nil;
  IsDelegating := False;
  if not FScanner.HasLineTerminatorBeforeNext then
  begin
    IsDelegating := Check(TToken.kMul);
    if IsDelegating or not (Peek in [TToken.kEos, TToken.kSemicolon, TToken.kRightBrace, TToken.kRightBracket,
      TToken.kRightParen, TToken.kColon, TToken.kComma, TToken.kIn]) then
      Expression := ParseAssignmentExpressionCoverGrammar;
  end;
  Inc(FFunctionState.SuspendCount);
  if not IsDelegating then
    Exit(FNodes.NewYield(Expression, Start, TOnAbruptResume.kOnExceptionThrow));
  { yield* in an async generator also waits for next, return and throw }
  if IsAsyncGeneratorFunction(FFunctionState.Kind) then
    Inc(FFunctionState.SuspendCount, 3);
  Result := FNodes.NewYieldStar(Expression, Start);
end;

{ --- operators --- }

function TParser.ParseConditionalExpression: TExpression;
var
  Start: LongInt;
begin
  Start := PeekPosition;
  Result := ParseLogicalExpression;
  if Peek = TToken.kConditional then
    Result := ParseConditionalChainExpression(Result, Start);
end;

function TParser.ParseConditionalChainExpression(Condition: TExpression; ConditionPosition: LongInt): TExpression;
var
  Chain: TConditionalChain;
  ThenExpression, ElseOrCondition: TExpression;
  ElsePosition: LongInt;
begin
  Chain := nil;
  while True do
  begin
    Consume(TToken.kConditional);
    ThenExpression := ParseAssignmentExpressionWithIn(True);
    ElsePosition := PeekPosition;
    Expect(TToken.kColon);
    ElseOrCondition := ParseConditionalChainAssignmentExpression;
    if (Chain = nil) and (Peek <> TToken.kConditional) then
      Exit(TConditional.Create(Condition, ThenExpression, ElseOrCondition, ConditionPosition));
    if Chain = nil then
      Chain := TConditionalChain.Create(ConditionPosition);
    Chain.AddChainEntry(Condition, ThenExpression, ConditionPosition);
    if Peek <> TToken.kConditional then
      Break;
    Condition := ElseOrCondition;
    ConditionPosition := ElsePosition;
  end;
  Chain.ElseExpression := ElseOrCondition;
  Result := Chain;
end;

function TParser.ParseLogicalExpression: TExpression;
begin
  { ?? may not be mixed with && and || }
  Result := ParseBinaryExpression(6);
  if Peek in [TToken.kAnd, TToken.kOr] then
    Result := ParseBinaryContinuation(Result, 4, TokenPrecedence(Peek, FAcceptIn))
  else if Peek = TToken.kNullish then
    Result := ParseCoalesceExpression(Result);
end;

function TParser.ParseCoalesceExpression(Expression: TExpression): TExpression;
var
  IsFirst: Boolean;
  Start: LongInt;
  Y: TExpression;
begin
  Result := Expression;
  IsFirst := True;
  while Peek = TToken.kNullish do
  begin
    Consume(TToken.kNullish);
    Start := PeekPosition;
    Y := ParseBinaryExpression(6);
    if IsFirst then
      Result := TBinaryOperation.Create(TToken.kNullish, Result, Y, Start)
    else
      CollapseNaryExpression(Result, Y, TToken.kNullish, Start);
    IsFirst := False;
  end;
end;

function TParser.ParseBinaryContinuation(X: TExpression; Precedence, Precedence1: LongInt): TExpression;
var
  Start: LongInt;
  Op: TToken;
  Y: TExpression;
begin
  repeat
    while TokenPrecedence(Peek, FAcceptIn) = Precedence1 do
    begin
      Start := PeekPosition;
      Op := Next;
      if Op = TToken.kExp then
        Y := ParseBinaryExpression(Precedence1)
      else
        Y := ParseBinaryExpression(Precedence1 + 1);
      if Op = TToken.kNotEq then
        X := TUnaryOperation.Create(TToken.kNot, TCompareOperation.Create(TToken.kEq, X, Y, Start), Start)
      else if Op = TToken.kNotEqStrict then
        X := TUnaryOperation.Create(TToken.kNot, TCompareOperation.Create(TToken.kEqStrict, X, Y, Start), Start)
      else if IsCompareOp(Op) then
        X := TCompareOperation.Create(Op, X, Y, Start)
      else if not ShortcutLiteralBinaryExpression(X, Y, Op, Start) and
        not CollapseNaryExpression(X, Y, Op, Start) then
        X := TBinaryOperation.Create(Op, X, Y, Start);
    end;
    Dec(Precedence1);
  until Precedence1 < Precedence;
  Result := X;
end;

function TParser.ParseBinaryExpression(Precedence: LongInt): TExpression;
var
  Precedence1: LongInt;
begin
  if Peek = TToken.kPrivateName then
  begin
    { #x in y }
    Result := ParsePropertyOrPrivatePropertyName;
    Precedence1 := TokenPrecedence(Peek, FAcceptIn);
    if (Peek = TToken.kIn) and (Precedence1 >= Precedence) then
      Exit(ParseBinaryContinuation(Result, Precedence, Precedence1));
    ReportUnexpectedToken(TToken.kPrivateName);
    Exit(FNodes.FailureExpression);
  end;
  Result := ParseUnaryExpression;
  Precedence1 := TokenPrecedence(Peek, FAcceptIn);
  if Precedence1 >= Precedence then
    Result := ParseBinaryContinuation(Result, Precedence, Precedence1);
end;

function TParser.ShortcutLiteralBinaryExpression(var X: TExpression; Y: TExpression; Op: TToken;
  APosition: LongInt): Boolean;
var
  A, B, Value: Double;
  Shift: LongInt;
begin
  Result := X.IsNumberLiteral and Y.IsNumberLiteral;
  if Result then
  begin
    A := TLiteral(X).AsNumber;
    B := TLiteral(Y).AsNumber;
    case Op of
      TToken.kAdd: Value := A + B;
      TToken.kSub: Value := A - B;
      TToken.kMul: Value := A * B;
      TToken.kDiv: Value := A / B;
      TToken.kMod: Value := Modulo(A, B);
      TToken.kExp: Value := Pow(A, B);
      TToken.kBitOr: Value := DoubleToInt32(A) or DoubleToInt32(B);
      TToken.kBitAnd: Value := DoubleToInt32(A) and DoubleToInt32(B);
      TToken.kBitXor: Value := DoubleToInt32(A) xor DoubleToInt32(B);
      TToken.kShl, TToken.kSar, TToken.kShr:
        begin
          Shift := DoubleToInt32(B) and 31;
          if Op = TToken.kShl then
            Value := LongInt(LongWord(DoubleToInt32(A)) shl Shift)
          else if Op = TToken.kSar then
            Value := SarLongint(DoubleToInt32(A), Shift)
          else
            Value := LongWord(DoubleToInt32(A)) shr Shift;
        end;
    else
      Exit(False);
    end;
    X := FNodes.NewNumberLiteral(Value, APosition);
  end
  else if Op = TToken.kAdd then
    Result := ShortcutStringLiteralAppendExpression(X, Y);
end;

function TParser.ShortcutStringLiteralAppendExpression(var X: TExpression; Y: TExpression): Boolean;
begin
  Result := Y.IsStringLiteral;
  if not Result then
    Exit;
  if X.IsStringLiteral then
    X := TLiteral.CreateConsString(FStrings.NewConsString(TLiteral(X).AsRawString, TLiteral(Y).AsRawString),
      X.Position)
  else if X.IsConsStringLiteral then
  begin
    TLiteral(X).AsConsString.AddString(TLiteral(Y).AsRawString);
    X.ClearParenthesized;
  end
  else
    Result := False;
end;

{ a + b + c is one node, so that long ones do not need a deep stack }
function TParser.CollapseNaryExpression(var X: TExpression; Y: TExpression; Op: TToken; APosition: LongInt): Boolean;
var
  Nary: TNaryOperation;
  Binary: TBinaryOperation;
  Last: TExpression;
begin
  Result := False;
  if not IsBinaryOp(Op) or (Op = TToken.kExp) then
    Exit;
  if X.NodeType = TNodeType.kBinaryOperation then
  begin
    Binary := TBinaryOperation(X);
    if Binary.Op <> Op then
      Exit;
    Nary := TNaryOperation.Create(Op, Binary.Left);
    Nary.AddSubsequent(Binary.Right, Binary.Position);
    X := Nary;
  end
  else if X.NodeType = TNodeType.kNaryOperation then
  begin
    Nary := TNaryOperation(X);
    if Nary.Op <> Op then
      Exit;
  end
  else
    Exit;
  { a + 'b' + 'c'  is  a + 'bc' }
  Last := Nary.Subsequent.Last.Expression;
  if (Op = TToken.kAdd) and ShortcutStringLiteralAppendExpression(Last, Y) then
    Nary.Subsequent.At(Nary.Subsequent.Count - 1).Expression := Last
  else
    Nary.AddSubsequent(Y, APosition);
  Nary.ClearParenthesized;
  Result := True;
end;

function TParser.BuildUnaryExpression(Expression: TExpression; Op: TToken; APosition: LongInt): TExpression;
begin
  if Expression.IsLiteral then
  begin
    if Op = TToken.kNot then
      Exit(TLiteral.CreateBoolean(Expression.ToBooleanIsFalse, APosition));
    if Expression.IsNumberLiteral then
      case Op of
        TToken.kAdd: Exit(Expression);
        TToken.kSub: Exit(FNodes.NewNumberLiteral(-TLiteral(Expression).AsNumber, APosition));
        TToken.kBitNot: Exit(FNodes.NewNumberLiteral(not DoubleToInt32(TLiteral(Expression).AsNumber), APosition));
      else
      end;
  end;
  Result := TUnaryOperation.Create(Op, Expression, APosition);
end;

function IsPrivateReference(Expression: TExpression): Boolean;
begin
  if Expression.NodeType = TNodeType.kOptionalChain then
    Expression := TOptionalChain(Expression).Expression;
  Result := Expression.IsProperty and TProperty(Expression).IsPrivateReference;
end;

function TParser.ParseUnaryOrPrefixExpression: TExpression;
var
  Op: TToken;
  Start, ExpressionStart: LongInt;
begin
  Op := Next;
  Start := Position;
  { !function... is likely to be called at once }
  if (Op = TToken.kNot) and (Peek = TToken.kFunction) then
    FFunctionState.NextFunctionIsLikelyCalled := True;
  CheckStackOverflow;
  ExpressionStart := PeekPosition;
  Result := ParseUnaryExpression;
  if IsUnaryOp(Op) then
  begin
    if Op = TToken.kDelete then
    begin
      if IsIdentifier(Result) and IsStrict then
      begin
        ReportMessage(TMessageTemplate.kStrictDelete);
        Exit(FNodes.FailureExpression);
      end;
      if IsPrivateReference(Result) then
      begin
        ReportMessage(TMessageTemplate.kDeletePrivateField);
        Exit(FNodes.FailureExpression);
      end;
    end;
    if Peek = TToken.kExp then
    begin
      ReportMessageAt(TScriptLocation.Create(Start, PeekEndPosition),
        TMessageTemplate.kUnexpectedTokenUnaryExponentiation);
      Exit(FNodes.FailureExpression);
    end;
    Exit(BuildUnaryExpression(Result, Op, Start));
  end;
  if not IsValidReferenceExpression(Result) then
    Result := RewriteInvalidReferenceExpression(Result, ExpressionStart, EndPosition,
      TMessageTemplate.kInvalidLhsInPrefixOp, False)
  else if IsIdentifier(Result) then
    FExpressionScope.MarkIdentifierAsAssigned;
  Result := TCountOperation.Create(Op, True, Result, Position);
end;

function TParser.ParseAwaitExpression: TExpression;
var
  Start: LongInt;
  Value: TExpression;
begin
  FExpressionScope.RecordParameterInitializerError(FScanner.Following.Location,
    TMessageTemplate.kAwaitExpressionFormalParameter);
  Start := PeekPosition;
  Consume(TToken.kAwait);
  if FScanner.Current.ContainsEscapes then
    ReportUnexpectedToken(TToken.kEscapedKeyword);
  CheckStackOverflow;
  Value := ParseUnaryExpression;
  if Peek = TToken.kExp then
  begin
    ReportMessageAt(TScriptLocation.Create(Start, PeekEndPosition),
      TMessageTemplate.kUnexpectedTokenUnaryExponentiation);
    Exit(FNodes.FailureExpression);
  end;
  Inc(FFunctionState.SuspendCount);
  Result := FNodes.NewAwait(Value, Start);
end;

function TParser.ParseUnaryExpression: TExpression;
begin
  if IsUnaryOrCountOp(Peek) then
    Result := ParseUnaryOrPrefixExpression
  else if (Peek = TToken.kAwait) and IsAwaitAllowed then
    Result := ParseAwaitExpression
  else
    Result := ParsePostfixExpression;
end;

function TParser.ParsePostfixExpression: TExpression;
var
  Start: LongInt;
  Op: TToken;
begin
  Start := PeekPosition;
  Result := ParseLeftHandSideExpression;
  if not IsCountOp(Peek) or FScanner.HasLineTerminatorBeforeNext then
    Exit;
  if not IsValidReferenceExpression(Result) then
    Result := RewriteInvalidReferenceExpression(Result, Start, EndPosition,
      TMessageTemplate.kInvalidLhsInPostfixOp, False);
  if IsIdentifier(Result) then
    FExpressionScope.MarkIdentifierAsAssigned;
  Op := Next;
  Result := TCountOperation.Create(Op, False, Result, Position);
end;

{ --- calls and properties --- }

function TParser.ParseLeftHandSideExpression: TExpression;
begin
  Result := ParseMemberExpression;
  if IsPropertyOrCall(Peek) then
    Result := ParseLeftHandSideContinuation(Result);
end;

function TParser.CheckPossibleEvalCall(Expression: TExpression; IsOptionalCall: Boolean): Boolean;
begin
  Result := IsIdentifier(Expression) and (AsIdentifier(Expression) = FStrings[TAstString.kEvalString]) and
    not IsOptionalCall;
  if Result then
  begin
    FFunctionState.ContainsFunctionOrEval := True;
    FScope.RecordEvalCall;
  end;
end;

function TParser.ParseAsyncCallOrArrowHead(Expression: TExpression; out IsArrowHead: Boolean): TExpression;
var
  Start: LongInt;
  Head: TExpressionScope;
  Snapshot: TScopeSnapshot;
  Arguments: TExpressionList;
  HasSpread: Boolean;
begin
  Start := Position;
  Head.EnterArrowHead(Self, TFunctionKind.kAsyncArrowFunction, PeekNextInfoId);
  Snapshot.Start(FScope);
  ParseArguments(Arguments, HasSpread, True);
  IsArrowHead := Peek = TToken.kArrow;
  if IsArrowHead then
  begin
    FNames.RemoveAsyncKeywordFromEnd;
    FNextArrowFunction.Scope := Head.ValidateAndCreateScope;
    FNextArrowFunction.FunctionLiteralId := Head.FunctionLiteralId;
    { the parameters may have had such a function in them }
    FNextArrowFunction.CouldBeImmediatelyInvoked := False;
    Snapshot.Reparent(FNextArrowFunction.Scope);
    if Arguments.Count = 0 then
      Result := TEmptyParentheses.Create(Start)
    else
    begin
      Result := ExpressionListToExpression(Arguments);
      Result.MarkParenthesized;
    end;
  end
  else
  begin
    Result := TCall.Create(Expression, Arguments, Start, HasSpread);
    Head.ValidateNoArrowHead;
    FNames.RemoveLastFunction;
  end;
  Snapshot.Finish;
  Head.Leave;
end;

function TParser.ParseLeftHandSideContinuation(Expression: TExpression): TExpression;
var
  HasOptional, IsOptional, IsArrowHead, HasSpread: Boolean;
  Start, EvalScopeInfoIndex: LongInt;
  Key: TExpression;
  Arguments: TExpressionList;
begin
  Result := Expression;
  if (Peek = TToken.kLeftParen) and IsIdentifier(Result) and (FScanner.Current.Token = TToken.kAsync) and
    not FScanner.HasLineTerminatorBeforeNext and not FScanner.Current.ContainsEscapes then
  begin
    Result := ParseAsyncCallOrArrowHead(Result, IsArrowHead);
    if IsArrowHead or not IsPropertyOrCall(Peek) then
      Exit;
  end;
  HasOptional := False;
  IsOptional := False;
  repeat
    case Peek of
      TToken.kQuestionPeriod:
        begin
          if IsOptional then
          begin
            ReportUnexpectedToken(Peek);
            Exit(FNodes.FailureExpression);
          end;
          Consume(TToken.kQuestionPeriod);
          IsOptional := True;
          HasOptional := True;
          if IsPropertyOrCall(Peek) then
            Continue;
          Start := Position;
          Key := ParsePropertyOrPrivatePropertyName;
          Result := TProperty.Create(Result, Key, Start, IsOptional);
        end;
      TToken.kLeftBracket:
        begin
          Consume(TToken.kLeftBracket);
          Start := Position;
          Key := ParseExpressionCoverGrammarWithIn;
          Result := TProperty.Create(Result, Key, Start, IsOptional);
          Expect(TToken.kRightBracket);
        end;
      TToken.kPeriod:
        begin
          if IsOptional then
          begin
            ReportUnexpectedToken(Next);
            Exit(FNodes.FailureExpression);
          end;
          Consume(TToken.kPeriod);
          Start := Position;
          Key := ParsePropertyOrPrivatePropertyName;
          Result := TProperty.Create(Result, Key, Start, IsOptional);
        end;
      TToken.kLeftParen:
        begin
          { the position is the one of the name that is called, if there is one }
          if IsCallable(FScanner.Current.Token) then
            Start := Position
          else
          begin
            Start := PeekPosition;
            if Result.IsFunctionLiteral then
              TFunctionLiteral(Result).SetShouldEagerCompile;
          end;
          ParseArguments(Arguments, HasSpread);
          EvalScopeInfoIndex := 0;
          if CheckPossibleEvalCall(Result, IsOptional) then
            EvalScopeInfoIndex := GetNextInfoId;
          Result := TCall.Create(Result, Arguments, Start, HasSpread, EvalScopeInfoIndex, IsOptional);
          FNames.RemoveLastFunction;
        end;
    else
      if HasOptional then
      begin
        ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kOptionalChainingNoTemplate);
        Exit(FNodes.FailureExpression);
      end;
      Result := ParseTemplateLiteral(Result, Position, True);
    end;
    IsOptional := False;
  until not IsPropertyOrCall(Peek);
  if HasOptional then
    Result := TOptionalChain.Create(Result);
end;

function TParser.ParseMemberWithNewExpression: TExpression;
var
  Start: LongInt;
  Arguments: TExpressionList;
  HasSpread: Boolean;
begin
  Consume(TToken.kNew);
  Start := Position;
  CheckStackOverflow;
  if Peek = TToken.kPeriod then
    Exit(ParseMemberExpressionContinuation(ParseNewTargetExpression));
  if Peek = TToken.kImport then
  begin
    Result := ParseMemberExpression;
    if Result.NodeType = TNodeType.kImportCallExpression then
    begin
      ReportMessage(TMessageTemplate.kImportCallNotNewExpression);
      Exit(FNodes.FailureExpression);
    end;
  end
  else
  begin
    Result := ParseMemberExpression;
    if Result.NodeType = TNodeType.kSuperCallReference then
    begin
      ReportMessage(TMessageTemplate.kUnexpectedSuper);
      Exit(FNodes.FailureExpression);
    end;
  end;
  if Peek = TToken.kLeftParen then
  begin
    ParseArguments(Arguments, HasSpread);
    Result := TCallNew.Create(Result, Arguments, Start, HasSpread);
    { new a().b }
    Exit(ParseMemberExpressionContinuation(Result));
  end;
  if Peek = TToken.kQuestionPeriod then
  begin
    ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kOptionalChainingNoNew);
    Exit(FNodes.FailureExpression);
  end;
  Arguments.Clear;
  Result := TCallNew.Create(Result, Arguments, Start, False);
end;

function TParser.ParseMemberExpression: TExpression;
begin
  Result := ParseMemberExpressionContinuation(ParsePrimaryExpression);
end;

function TParser.ParseMemberExpressionContinuation(Expression: TExpression): TExpression;
var
  Start: LongInt;
  Key: TExpression;
begin
  Result := Expression;
  while IsMember(Peek) do
    case Peek of
      TToken.kLeftBracket:
        begin
          Consume(TToken.kLeftBracket);
          Start := Position;
          Key := ParseExpressionCoverGrammarWithIn;
          Result := TProperty.Create(Result, Key, Start);
          if Key.IsPropertyName then
            FNames.PushLiteralName(TLiteral(Key).AsRawString)
          else
            FNames.PushLiteralName(FStrings[TAstString.kComputedString]);
          Expect(TToken.kRightBracket);
        end;
      TToken.kPeriod:
        begin
          Consume(TToken.kPeriod);
          Start := PeekPosition;
          Key := ParsePropertyOrPrivatePropertyName;
          Result := TProperty.Create(Result, Key, Start);
        end;
    else
      if FScanner.Current.Token = TToken.kIdentifier then
        Start := Position
      else
      begin
        Start := PeekPosition;
        if Result.IsFunctionLiteral then
          TFunctionLiteral(Result).SetShouldEagerCompile;
      end;
      Result := ParseTemplateLiteral(Result, Start, True);
    end;
end;

function TParser.ParseImportExpressions: TExpression;
var
  Start: LongInt;
  Specifier, Options: TExpression;
  Arguments: TExpressionList;
  SavedAcceptIn: Boolean;
begin
  Consume(TToken.kImport);
  Start := Position;
  Result := FNodes.FailureExpression;
  if Check(TToken.kPeriod) then
  begin
    ExpectContextualKeyword(FStrings[TAstString.kMetaString], 'import.meta', Start);
    if not FInfo.IsModule then
    begin
      ReportMessage(TMessageTemplate.kImportMetaOutsideModule);
      Exit;
    end;
    Arguments.Clear;
    Exit(TCallRuntime.Create(TRuntimeFunctionId.kInlineGetImportMetaObject, Arguments, Start));
  end;
  if Peek <> TToken.kLeftParen then
  begin
    if FInfo.IsModule then
      ReportUnexpectedToken(Next)
    else
      ReportMessage(TMessageTemplate.kImportOutsideModule);
    Exit;
  end;
  Consume(TToken.kLeftParen);
  if Peek = TToken.kRightParen then
  begin
    ReportMessage(TMessageTemplate.kImportMissingSpecifier);
    Exit;
  end;
  SavedAcceptIn := FAcceptIn;
  FAcceptIn := True;
  Specifier := ParseAssignmentExpressionCoverGrammar;
  Options := nil;
  if Check(TToken.kComma) and (Peek <> TToken.kRightParen) then
  begin
    Options := ParseAssignmentExpressionCoverGrammar;
    Check(TToken.kComma);
  end;
  Expect(TToken.kRightParen);
  FAcceptIn := SavedAcceptIn;
  Result := TImportCallExpression.Create(Specifier, TModuleImportPhase.kEvaluation, Options, Start);
end;

function TParser.ParseSuperExpression: TExpression;
var
  Start: LongInt;
  Receiver: TDeclarationScope;
  Kind: TFunctionKind;
  HomeObjectName: TAstString;
  Proxy: TVariableProxy;
begin
  Consume(TToken.kSuper);
  Start := Position;
  Receiver := FScope.GetReceiverScope;
  Kind := Receiver.FunctionKind;
  Result := FNodes.FailureExpression;
  if IsConciseMethod(Kind) or IsAccessorFunction(Kind) or IsClassConstructor(Kind) then
  begin
    if IsProperty(Peek) then
    begin
      if (Peek = TToken.kPeriod) and (PeekAhead = TToken.kPrivateName) then
      begin
        Consume(TToken.kPeriod);
        Consume(TToken.kPrivateName);
        ReportMessage(TMessageTemplate.kUnexpectedPrivateField);
        Exit;
      end;
      if Peek = TToken.kQuestionPeriod then
      begin
        Consume(TToken.kQuestionPeriod);
        ReportMessage(TMessageTemplate.kOptionalChainingNoSuper);
        Exit;
      end;
      Receiver.RecordSuperPropertyUsage;
      UseThis;
      HomeObjectName := TAstString.kDotHomeObjectString;
      if IsStatic(Kind) then
        HomeObjectName := TAstString.kDotStaticHomeObjectString;
      Proxy := NewUnresolved(FStrings[HomeObjectName], Start);
      Proxy.IsHomeObject := True;
      Exit(TSuperPropertyReference.Create(Proxy, Start));
    end;
    { new super() is never allowed }
    if (Peek = TToken.kLeftParen) and IsDerivedConstructor(Kind) then
    begin
      { it gives this its value }
      FExpressionScope.RecordThisUse;
      UseThis;
      Exit(NewSuperCallReference(Start));
    end;
  end;
  ReportMessage(TMessageTemplate.kUnexpectedSuper);
end;

function TParser.NewSuperCallReference(APosition: LongInt): TSuperCallReference;
var
  NewTarget, ThisFunction: TVariableProxy;
begin
  NewTarget := NewUnresolved(FStrings[TAstString.kDotNewTargetString], APosition);
  ThisFunction := NewUnresolved(FStrings[TAstString.kDotThisFunctionString], APosition);
  Result := TSuperCallReference.Create(NewTarget, ThisFunction, APosition);
end;

function TParser.ParseNewTargetExpression: TExpression;
var
  Start: LongInt;
begin
  Start := Position;
  Consume(TToken.kPeriod);
  ExpectContextualKeyword(FStrings[TAstString.kTargetString], 'new.target', Start);
  if not FScope.GetReceiverScope.IsFunctionScope then
  begin
    ReportMessage(TMessageTemplate.kUnexpectedNewTarget);
    Exit(FNodes.FailureExpression);
  end;
  Result := NewUnresolved(FStrings[TAstString.kDotNewTargetString], Start);
  TVariableProxy(Result).IsNewTarget := True;
end;

function TParser.ParseTemplateLiteral(Tag: TExpression; Start: LongInt; IsTagged: Boolean): TExpression;
var
  Cooked, Raw: TAstStringList;
  Expressions, Arguments: TExpressionList;
  FirstPosition, ExpressionPosition: LongInt;
  Token: TToken;

  procedure AddSpan;
  var
    IsValid: Boolean;
    RawText: TAstRawString;
  begin
    IsValid := CheckTemplateEscapes(not IsTagged);
    RawText := FScanner.CurrentRawSymbol(FStrings);
    if IsValid then
      Cooked.Add(GetSymbol)
    else
      Cooked.Add(nil);
    Raw.Add(RawText);
  end;

begin
  if IsTagged then
    { each time it runs there is one object for the texts, which an eval may not share with the next }
    FInfo.AllowEvalCache := False;
  Cooked.Clear;
  Raw.Clear;
  Expressions.Clear;
  Token := Next;
  FirstPosition := Position;
  AddSpan;
  while Token = TToken.kTemplateSpan do
  begin
    ExpressionPosition := PeekPosition;
    Expressions.Add(ParseExpressionCoverGrammarWithIn);
    if IsTagged and (Expressions.Count + 2 > kMaxArguments) then
    begin
      ReportMessageAt(TScriptLocation.Create(ExpressionPosition, PeekPosition), TMessageTemplate.kTooManyArguments);
      Exit(FNodes.FailureExpression);
    end;
    if Peek <> TToken.kRightBrace then
    begin
      ReportMessageAt(TScriptLocation.Create(ExpressionPosition, PeekPosition),
        TMessageTemplate.kUnterminatedTemplateExpr);
      Exit(FNodes.FailureExpression);
    end;
    { the brace is the beginning of the next text }
    Token := FScanner.ScanTemplateContinuation;
    Next;
    AddSpan;
  end;
  if Tag <> nil then
  begin
    Arguments.Clear;
    Arguments.Add(TGetTemplateObject.Create(Cooked, Raw, FirstPosition));
    Arguments.AddAll(Expressions);
    Result := TCall.CreateTaggedTemplate(Tag, Arguments, FirstPosition);
  end
  else if Cooked.Count = 1 then
    Result := TLiteral.CreateString(Cooked[0], FirstPosition)
  else
    Result := TTemplateLiteral.Create(Cooked, Expressions, FirstPosition);
end;

function TParser.ParseV8Intrinsic: TExpression;
var
  Start: LongInt;
  Name: TAstRawString;
  Arguments: TExpressionList;
  HasSpread: Boolean;
  Id: TRuntimeFunctionId;
begin
  Start := PeekPosition;
  Consume(TToken.kMod);
  { it may be a word that is reserved }
  Name := ParseIdentifier;
  Result := FNodes.FailureExpression;
  if Peek <> TToken.kLeftParen then
  begin
    ReportUnexpectedToken(Peek);
    Exit;
  end;
  ParseArguments(Arguments, HasSpread);
  if HasSpread then
  begin
    ReportMessageAt(TScriptLocation.Create(Start, Position), TMessageTemplate.kIntrinsicWithSpread);
    Exit;
  end;
  if not FindRuntimeFunction(Name.Chars, Name.Length, Id) then
    ReportMessage(TMessageTemplate.kNotDefined, Name.Text)
  else if (kRuntimeFunctions[Id].ArgumentCount <> -1) and
    (kRuntimeFunctions[Id].ArgumentCount <> Arguments.Count) then
    ReportMessage(TMessageTemplate.kRuntimeWrongNumArgs)
  else
    Result := TCallRuntime.Create(Id, Arguments, Start);
end;

{ --- arrays and objects --- }

function TParser.ParsePossibleDestructuringSubPattern(Accumulation: PAccumulationScope): TExpression;
var
  Start: LongInt;
begin
  if Accumulation <> nil then
    Accumulation.Accumulate;
  Start := PeekPosition;
  Result := ParseAssignmentExpressionCoverGrammar;
  if IsValidReferenceExpression(Result) then
  begin
    if IsIdentifier(Result) then
    begin
      { it can be assigned to, but not be declared }
      if Result.IsParenthesized then
        FExpressionScope.RecordDeclarationError(LocationFrom(Start), TMessageTemplate.kInvalidDestructuringTarget);
      ClassifyParameter(AsIdentifier(Result), Start, EndPosition);
    end
    else
    begin
      FExpressionScope.RecordDeclarationError(LocationFrom(Start), TMessageTemplate.kInvalidPropertyBindingPattern);
      if Accumulation <> nil then
        Accumulation.ValidateExpression;
    end;
  end
  else if Result.IsParenthesized or not Result.IsPattern and not Result.IsAssignment then
    FExpressionScope.RecordPatternError(LocationFrom(Start), TMessageTemplate.kInvalidDestructuringTarget);
end;

function TParser.ParseArrayLiteral: TExpression;
var
  Start, FirstSpreadIndex, SpreadStart, ExpressionStart: LongInt;
  Values: TExpressionList;
  Accumulation: TAccumulationScope;
  Element, Argument: TExpression;
  SavedAcceptIn: Boolean;
begin
  Start := PeekPosition;
  Values.Clear;
  FirstSpreadIndex := -1;
  Consume(TToken.kLeftBracket);
  Accumulation.Enter(FExpressionScope);
  SavedAcceptIn := FAcceptIn;
  FAcceptIn := True;
  while not Check(TToken.kRightBracket) do
  begin
    if Peek = TToken.kComma then
      Element := TLiteral.CreateOddball(TLiteralType.kTheHole, kNoSourcePosition)
    else if Check(TToken.kEllipsis) then
    begin
      SpreadStart := Position;
      ExpressionStart := PeekPosition;
      Argument := ParsePossibleDestructuringSubPattern(@Accumulation);
      Element := TSpread.Create(Argument, SpreadStart, ExpressionStart);
      if FirstSpreadIndex < 0 then
        FirstSpreadIndex := Values.Count;
      if Argument.IsAssignment then
        FExpressionScope.RecordPatternError(LocationFrom(SpreadStart), TMessageTemplate.kInvalidDestructuringTarget);
      if Peek = TToken.kComma then
        FExpressionScope.RecordPatternError(LocationFrom(SpreadStart), TMessageTemplate.kElementAfterRest);
    end
    else
      Element := ParsePossibleDestructuringSubPattern(@Accumulation);
    Values.Add(Element);
    if Peek <> TToken.kRightBracket then
    begin
      Expect(TToken.kComma);
      if Element.IsFailureExpression then
      begin
        FAcceptIn := SavedAcceptIn;
        Exit(Element);
      end;
    end;
  end;
  FAcceptIn := SavedAcceptIn;
  Accumulation.Leave;
  Result := TArrayLiteral.Create(Values, FirstSpreadIndex, Start);
end;

function TParser.ParseProperty(var Info: TParsePropertyInfo): TExpression;
var
  Token: TToken;
  Start: LongInt;
  Index: LongWord;
  IsArrayIndex, SavedAcceptIn: Boolean;

  { async, get or set, which turned out to be the name itself }
  function TakeAsName: TExpression;
  begin
    Info.Name := GetSymbol;
    FNames.PushLiteralName(Info.Name);
    Result := TLiteral.CreateString(Info.Name, Position);
  end;

begin
  if Check(TToken.kAsync) then
  begin
    Token := Peek;
    if (Token <> TToken.kMul) and Info.ParseKindFromToken(Token) or FScanner.HasLineTerminatorBeforeNext then
      Exit(TakeAsName);
    if FScanner.Current.ContainsEscapes then
      ReportUnexpectedToken(TToken.kEscapedKeyword);
    Info.FunctionFlags := [TParseFunctionFlag.kIsAsync];
    Info.Kind := TParsePropertyKind.kMethod;
  end;
  if Check(TToken.kMul) then
  begin
    Include(Info.FunctionFlags, TParseFunctionFlag.kIsGenerator);
    Info.Kind := TParsePropertyKind.kMethod;
  end;
  if (Info.Kind = TParsePropertyKind.kNotSet) and (Peek in [TToken.kGet, TToken.kSet]) then
  begin
    Token := Next;
    if Info.ParseKindFromToken(Peek) then
      Exit(TakeAsName);
    if FScanner.Current.ContainsEscapes then
      ReportUnexpectedToken(TToken.kEscapedKeyword);
    if Token = TToken.kGet then
      Info.Kind := TParsePropertyKind.kAccessorGetter
    else
      Info.Kind := TParsePropertyKind.kAccessorSetter;
  end;

  Start := PeekPosition;
  IsArrayIndex := False;
  Index := 0;
  case Peek of
    TToken.kPrivateName:
      begin
        Info.IsPrivate := True;
        Consume(TToken.kPrivateName);
        if Info.Kind = TParsePropertyKind.kNotSet then
          Info.ParseKindFromToken(Peek);
        Info.Name := GetSymbol;
        if not Info.IsInClass then
        begin
          ReportUnexpectedToken(TToken.kPrivateName);
          Info.Kind := TParsePropertyKind.kNotSet;
          Exit(FNodes.FailureExpression);
        end;
      end;
    TToken.kString:
      begin
        Consume(TToken.kString);
        Info.Name := GetSymbol;
        IsArrayIndex := Info.Name.AsArrayIndex(Index);
      end;
    TToken.kSmi:
      begin
        Consume(TToken.kSmi);
        Index := FScanner.Current.SmiValue;
        IsArrayIndex := True;
        { 010 has the name 8, which is only wrong as the name of a function }
        Info.Name := GetSymbol;
      end;
    TToken.kNumber:
      begin
        Consume(TToken.kNumber);
        Info.Name := FStrings.GetString(UnicodeString(NumberToEcmaString(FScanner.DoubleValue)));
        IsArrayIndex := Info.Name.AsArrayIndex(Index);
      end;
    TToken.kBigInt:
      begin
        Consume(TToken.kBigInt);
        Info.Name := FStrings.GetString(BigIntLiteralToDecimal(FScanner.BigIntLiteral));
        IsArrayIndex := Info.Name.AsArrayIndex(Index);
      end;
    TToken.kLeftBracket:
      begin
        Info.Name := nil;
        Info.IsComputedName := True;
        Consume(TToken.kLeftBracket);
        Result := ParseAssignmentExpressionWithIn(True);
        Expect(TToken.kRightBracket);
        if Info.Kind = TParsePropertyKind.kNotSet then
          Info.ParseKindFromToken(Peek);
        Exit;
      end;
  else
    if (Peek = TToken.kEllipsis) and (Info.Kind = TParsePropertyKind.kNotSet) then
    begin
      Info.Name := nil;
      Consume(TToken.kEllipsis);
      SavedAcceptIn := FAcceptIn;
      FAcceptIn := True;
      Start := PeekPosition;
      Result := ParsePossibleDestructuringSubPattern(Info.AccumulationScope);
      Info.Kind := TParsePropertyKind.kSpread;
      if not IsValidReferenceExpression(Result) then
      begin
        FExpressionScope.RecordDeclarationError(LocationFrom(Start), TMessageTemplate.kInvalidRestBindingPattern);
        FExpressionScope.RecordPatternError(LocationFrom(Start), TMessageTemplate.kInvalidRestAssignmentPattern);
      end;
      if Peek <> TToken.kRightBrace then
        FExpressionScope.RecordPatternError(FScanner.Current.Location, TMessageTemplate.kElementAfterRest);
      FAcceptIn := SavedAcceptIn;
      Exit;
    end;
    Info.Name := ParsePropertyName;
  end;
  if Info.Kind = TParsePropertyKind.kNotSet then
    Info.ParseKindFromToken(Peek);
  FNames.PushLiteralName(Info.Name);
  if IsArrayIndex then
    Result := FNodes.NewNumberLiteral(Index, Start)
  else
    Result := TLiteral.CreateString(Info.Name, Start);
end;

function MethodKindFor(IsStatic: Boolean; Flags: TParseFunctionFlags): TFunctionKind;
const
  kKinds: array[Boolean, Boolean, Boolean] of TFunctionKind = (
    ((TFunctionKind.kConciseMethod, TFunctionKind.kAsyncConciseMethod),
    (TFunctionKind.kConciseGeneratorMethod, TFunctionKind.kAsyncConciseGeneratorMethod)),
    ((TFunctionKind.kStaticConciseMethod, TFunctionKind.kStaticAsyncConciseMethod),
    (TFunctionKind.kStaticConciseGeneratorMethod, TFunctionKind.kStaticAsyncConciseGeneratorMethod)));
begin
  Result := kKinds[IsStatic, TParseFunctionFlag.kIsGenerator in Flags, TParseFunctionFlag.kIsAsync in Flags];
end;

function TParser.ParseObjectPropertyDefinition(var Info: TParsePropertyInfo; var HasSeenProto: Boolean):
  TObjectLiteralProperty;
var
  NameToken: TToken;
  NextLocation: TScriptLocation;
  NameExpression, Value, Left, Right: TExpression;
  Name: TAstRawString;
  SavedAcceptIn: Boolean;

  { with the scope of the object, in which super is found }
  function ParseMethod(Kind: TFunctionKind): TFunctionLiteral;
  var
    SavedScope: TScope;
  begin
    FExpressionScope.RecordPatternError(LocationFrom(NextLocation.Start),
      TMessageTemplate.kInvalidDestructuringTarget);
    if (Info.Kind <> TParsePropertyKind.kMethod) and not Info.IsComputedName then
      { also a number is a string here }
      NameExpression := TLiteral.CreateString(Name, NameExpression.Position);
    SavedScope := FScope;
    if FObjectLiteralScope <> nil then
      FScope := FObjectLiteralScope;
    Result := ParseFunctionLiteral(Name, FScanner.Current.Location, TFunctionNameValidity.kSkipFunctionNameCheck,
      Kind, NextLocation.Start, TFunctionSyntaxKind.kAccessorOrMethod, LanguageMode);
    FScope := SavedScope;
  end;

begin
  NameToken := Peek;
  NextLocation := FScanner.Following.Location;
  NameExpression := ParseProperty(Info);
  Name := Info.Name;
  case Info.Kind of
    TParsePropertyKind.kSpread:
      begin
        Info.IsComputedName := True;
        Info.IsRest := True;
        Result := TObjectLiteralProperty.Create(TLiteral.CreateOddball(TLiteralType.kTheHole, kNoSourcePosition),
          NameExpression, TObjectLiteralPropertyKind.SPREAD, True);
      end;
    TParsePropertyKind.kValue:
      begin
        if not Info.IsComputedName and FScanner.CurrentLiteralEquals('__proto__') then
        begin
          if HasSeenProto then
            FExpressionScope.RecordExpressionError(FScanner.Current.Location, TMessageTemplate.kDuplicateProto);
          HasSeenProto := True;
        end;
        Consume(TToken.kColon);
        SavedAcceptIn := FAcceptIn;
        FAcceptIn := True;
        Value := ParsePossibleDestructuringSubPattern(Info.AccumulationScope);
        FAcceptIn := SavedAcceptIn;
        Result := TObjectLiteralProperty.Create(FStrings, NameExpression, Value, Info.IsComputedName);
        SetFunctionNameFromProperty(Result, Name);
      end;
    TParsePropertyKind.kAssign, TParsePropertyKind.kShorthandOrClassField, TParsePropertyKind.kShorthand:
      begin
        { a  or, in a pattern,  a = value }
        if not ClassifyPropertyIdentifier(NameToken, Info) then
          Exit(nil);
        Left := ExpressionFromIdentifier(Name, NextLocation.Start);
        if not IsAssignableIdentifier(Left) then
          FExpressionScope.RecordPatternError(NextLocation, TMessageTemplate.kStrictEvalArguments);
        Value := Left;
        if Check(TToken.kAssign) then
        begin
          Right := ParseAssignmentExpressionWithIn(True);
          Value := FNodes.NewAssignment(TToken.kAssign, Left, Right, kNoSourcePosition);
          SetFunctionNameFromIdentifier(Right, Left);
          FExpressionScope.RecordExpressionError(LocationFrom(NextLocation.Start),
            TMessageTemplate.kInvalidCoverInitializedName);
        end;
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.COMPUTED, False);
        SetFunctionNameFromProperty(Result, Name);
      end;
    TParsePropertyKind.kMethod:
      begin
        Value := ParseMethod(MethodKindFor(False, Info.FunctionFlags));
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.COMPUTED,
          Info.IsComputedName);
        SetFunctionNameFromProperty(Result, Name);
      end;
    TParsePropertyKind.kAccessorGetter:
      begin
        Value := ParseMethod(TFunctionKind.kGetterFunction);
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.GETTER,
          Info.IsComputedName);
        SetFunctionNameFromProperty(Result, Name, FStrings[TAstString.kGetSpaceString]);
      end;
    TParsePropertyKind.kAccessorSetter:
      begin
        Value := ParseMethod(TFunctionKind.kSetterFunction);
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.SETTER,
          Info.IsComputedName);
        SetFunctionNameFromProperty(Result, Name, FStrings[TAstString.kSetSpaceString]);
      end;
  else
    ReportUnexpectedToken(Next);
    Result := nil;
  end;
end;

function TParser.ParseObjectLiteral: TExpression;
var
  Start, BoilerplateCount, Mark: LongInt;
  Properties: TZoneList<TObjectLiteralProperty>;
  HasComputedNames, HasRestProperty, HasSeenProto: Boolean;
  Accumulation: TAccumulationScope;
  BlockScope, SavedObjectLiteralScope: TScope;
  Info: TParsePropertyInfo;
  Each: TObjectLiteralProperty;
  HomeObject: TVariable;
begin
  Start := PeekPosition;
  Properties.Clear;
  BoilerplateCount := 0;
  HasComputedNames := False;
  HasRestProperty := False;
  HasSeenProto := False;
  Consume(TToken.kLeftBrace);
  Accumulation.Enter(FExpressionScope);
  { for super in the methods. It goes away again if there is none }
  BlockScope := NewScope(TScopeType.BLOCK_SCOPE);
  BlockScope.IsBlockScopeForObjectLiteral := True;
  BlockScope.StartPosition := Start;
  SavedObjectLiteralScope := FObjectLiteralScope;
  FObjectLiteralScope := BlockScope;
  while not Check(TToken.kRightBrace) do
  begin
    Mark := FNames.Enter;
    Info.Start(False, @Accumulation);
    Each := ParseObjectPropertyDefinition(Info, HasSeenProto);
    if Each = nil then
    begin
      FNames.Leave(Mark);
      FObjectLiteralScope := SavedObjectLiteralScope;
      Exit(FNodes.FailureExpression);
    end;
    if Info.IsComputedName then
      HasComputedNames := True;
    if Info.IsRest then
      HasRestProperty := True;
    if not Each.IsPrototype and not HasComputedNames then
      Inc(BoilerplateCount);
    Properties.Add(Each);
    if Peek <> TToken.kRightBrace then
      Expect(TToken.kComma);
    FNames.Infer;
    FNames.Leave(Mark);
  end;
  FObjectLiteralScope := SavedObjectLiteralScope;
  HomeObject := nil;
  if BlockScope.NeedsHomeObject then
  begin
    HomeObject := BlockScope.DeclareHomeObjectVariable(FStrings);
    BlockScope.EndPosition := EndPosition;
  end
  else
    BlockScope.FinalizeBlockScope;
  { a pattern with ... is a call with all of the names }
  if HasRestProperty and (Properties.Count > kMaxArguments) then
    FExpressionScope.RecordPatternError(TScriptLocation.Create(Start, Position),
      TMessageTemplate.kTooManyArguments);
  Accumulation.Leave;
  Result := TObjectLiteral.Create(Properties, BoilerplateCount, Start, HasRestProperty, HomeObject);
  TObjectLiteral(Result).CalculateEmitStore;
end;
