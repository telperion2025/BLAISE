{ TParser: expressions }

{ --- small ones --- }

{ a name used as a value }
function TParser.ExpressionFromIdentifier(Name: TAstRawString; Start: LongInt; InferName: Boolean): TVariableProxy;
begin
  if InferName then
    FNames.PushVariableName(Name);
  Result := FExpressionScope.NewVariable(Name, Start);
end;

{ numbers, strings, null, true and false }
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

{ a, b, c }
function TParser.ExpressionListToExpression(const List: TExpressionList): TExpression;
var
  I: LongInt;
begin
  Result := List[0];
  if List.Count = 1 then
    Exit;
  if List.Count = 2 then
    { two are the usual case }
    Exit(TBinaryOperation.Create(TToken.kComma, Result, List[1], List[1].Position));
  Result := TNaryOperation.Create(TToken.kComma, Result);
  for I := 1 to List.Count - 1 do
    TNaryOperation(Result).AddSubsequent(List[I], List[I].Position);
end;

{ code that throws a ReferenceError when it is reached }
function TParser.NewThrowReferenceError(Message: TMessageTemplate; Start: LongInt): TExpression;
var
  Arguments: TExpressionList;
begin
  Arguments.Clear;
  Arguments.Add(TLiteral.CreateSmi(Ord(Message), Start));
  Arguments.Add(TLiteral.CreateString(FStrings[TAstString.kEmptyString], Start));
  Result := TThrow.Create(TCallRuntime.Create(TRuntimeFunctionId.kNewReferenceError, Arguments, Start), Start);
end;

{ something that cannot be assigned to }
function TParser.RewriteInvalidReferenceExpression(Expression: TExpression; Start, Stop: LongInt;
  Message: TMessageTemplate; EarlyError: Boolean): TExpression;
var
  Location: TScriptLocation;
begin
  Location := TScriptLocation.Create(Start, Stop);
  { eval = 1 and arguments = 1 in strict code }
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

{ u and v cannot be there both }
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
  { a zone of its own, which can go at once }
  ActiveZone := Zone;
  Result := TRegExpError.kNone;
  if not ParseRegExp(Pattern.Chars, Pattern.Length, False, Flags, Data) then
    Result := Data.Error;
  ActiveZone := Before;
  Zone.Free;
end;

{ /pattern/flags. The scanner only sees a / until it is asked for more }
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
  { the pattern itself }
  Pattern := FScanner.NextSymbol(FStrings);
  if not FScanner.ScanRegExpFlags(Flags) or not VerifyFlags(Flags) then
  begin
    Next;
    ReportMessage(TMessageTemplate.kMalformedRegExpFlags);
    Exit(FNodes.FailureExpression);
  end;
  Next;
  { the script has an error even if the expression is never used }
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

{ a name, or [...] or a pattern for an object, where a variable is declared }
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
  { patterns can be in patterns }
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

{ the smallest parts of an expression }
function TParser.ParsePrimaryExpression: TExpression;
var
  Start: LongInt;
  Token: TToken;
  Kind: TFunctionKind;
  Head: TExpressionScope;
  Name: TAstRawString;
begin
  { long scripts could otherwise fill the stack of the program }
  CheckStackOverflow;
  Start := PeekPosition;
  Token := Peek;
  { a name, unless it begins an arrow function }
  if IsAnyIdentifier(Token) then
  begin
    Consume(Token);
    Kind := TFunctionKind.kArrowFunction;
    { async is only special if a function follows in the same line }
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
    { just a name }
    if Peek <> TToken.kArrow then
      Exit(ExpressionFromIdentifier(ParseAndClassifyIdentifier(Token), Start));
    { x => ... }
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
        { this.a: one node is enough for all of them, as the position is never
          needed }
        if Peek in [TToken.kPeriod, TToken.kQuestionPeriod] then
          Exit(FNodes.ThisExpression);
        Exit(TThisExpression.Create(Start));
      end;
    { what looked like a division begins a regular expression }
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
    { %Name(...) }
    TToken.kMod:
      if FInfo.AllowNativesSyntax then
        Exit(ParseV8Intrinsic);
  else
  end;
  ReportUnexpectedToken(Next);
  Result := FNodes.FailureExpression;
end;

{ (a, b), () => and (a, b) => }
function TParser.ParseParenthesized(Start: LongInt): TExpression;
var
  Head: TExpressionScope;
  Snapshot: TScopeSnapshot;
  CouldBeImmediatelyInvoked: Boolean;
begin
  { whether it is the one or the other is only known after the closing bracket }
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
  { functions and variables within move to the arrow function, if it is one }
  Snapshot.Start(FScope);
  Head.EnterArrowHead(Self, TFunctionKind.kArrowFunction, PeekNextInfoId);
  { (function... is likely to be called at once }
  FPositionAfterOpenParenthesis := PeekPosition;
  if (Peek = TToken.kFunction) or (Peek = TToken.kAsync) and (PeekAhead = TToken.kFunction) then
    FFunctionState.NextFunctionIsLikelyCalled := True;
  Result := ParseExpressionCoverGrammarWithIn;
  Result.MarkParenthesized;
  Expect(TToken.kRightParen);
  { it was one }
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

{ an expression, and nothing else }
function TParser.ParseExpression: TExpression;
var
  Within: TExpressionScope;
begin
  Within.EnterExpression(Self);
  Result := ParseExpressionCoverGrammarWithIn;
  Within.ValidateExpression;
  Within.Leave;
end;

{ the same without a comma }
function TParser.ParseAssignmentExpression: TExpression;
var
  Within: TExpressionScope;
begin
  Within.EnterExpression(Self);
  Result := ParseAssignmentExpressionCoverGrammar;
  Within.ValidateExpression;
  Within.Leave;
end;

{ the same for what comes between ? and : }
function TParser.ParseConditionalChainAssignmentExpression: TExpression;
var
  Within: TExpressionScope;
begin
  Within.EnterExpression(Self);
  Result := ParseConditionalChainAssignmentExpressionCoverGrammar;
  Within.ValidateExpression;
  Within.Leave;
end;

{ for (a in b): there the first in does not belong to a }
function TParser.ParseAssignmentExpressionWithIn(AcceptIn: Boolean): TExpression;
var
  Saved: Boolean;
begin
  Saved := FAcceptIn;
  FAcceptIn := AcceptIn;
  Result := ParseAssignmentExpression;
  FAcceptIn := Saved;
end;

{ in brackets, in is always allowed }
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

{ one or more with commas between, which can also be the parameters of an arrow
  function }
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
    { only parameters can end with ... }
    if Peek = TToken.kEllipsis then
    begin
      Result := ParseArrowParametersWithRest(List, Accumulation, VariableIndex);
      Accumulation.Leave;
      Exit;
    end;
    Start := PeekPosition;
    Result := ParseAssignmentExpressionCoverGrammar;
    { remembers if it could not be a parameter }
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

{ (a, ...b) => }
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
  { it cannot have a default value }
  if Peek = TToken.kAssign then
  begin
    ReportMessage(TMessageTemplate.kRestDefaultInitializer);
    Exit;
  end;
  { and nothing can come behind it }
  if Peek = TToken.kComma then
  begin
    ReportMessage(TMessageTemplate.kParamAfterRest);
    Exit;
  end;
  FExpressionScope.SetInitializers(SeenVariables, PeekPosition);
  { and it must be an arrow function }
  if (Peek <> TToken.kRightParen) or (PeekAhead <> TToken.kArrow) then
  begin
    ReportUnexpectedTokenAt(Ellipsis, TToken.kEllipsis);
    Exit;
  end;
  List.Add(TSpread.Create(Pattern, Ellipsis.Start, PatternPosition));
  Result := ExpressionListToExpression(List);
end;

{ what is in the brackets of a call. For async(...) it can also be parameters }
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
    { async (a, b) => may still come }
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
    { ...a }
    if IsSpread then
    begin
      HasSpread := True;
      Argument := TSpread.Create(Argument, Start, ExpressionStart);
    end;
    Arguments.Add(Argument);
    VariableIndex := FExpressionScope.SetInitializers(VariableIndex, PeekPosition);
    { a comma at the end is allowed }
    if not Check(TToken.kComma) then
      Break;
  end;
  FAcceptIn := SavedAcceptIn;
  Accumulation.Leave;
  { the count has to fit into the frame }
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

{ a part of a ? b : c, where another ? is left to the caller }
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

{ all but the comma: assignments, arrow functions, yield, conditions }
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

{ => is there. What came before it was parsed as an expression }
function TParser.ParseArrowFunctionContinuation(Start: LongInt; Expression: TExpression): TExpression;
var
  Location: TScriptLocation;
  Scope: TDeclarationScope;
  Parameters: TFormalParameters;
  Id, I: LongInt;
  CouldBeImmediatelyInvoked: Boolean;
begin
  Location := LocationFrom(Start);
  { the brackets are missing }
  if not IsIdentifier(Expression) and not Expression.IsParenthesized then
  begin
    if Expression.Position <> kNoSourcePosition then
      Start := Expression.Position;
    ReportMessageAt(TScriptLocation.Create(Start, Position), TMessageTemplate.kMalformedArrowFunParamList);
    Exit(FNodes.FailureExpression);
  end;
  { what is known of it was put aside when the bracket was closed }
  Scope := FNextArrowFunction.Scope;
  Id := FNextArrowFunction.FunctionLiteralId;
  Scope.StartPosition := Start;
  Parameters := TFormalParameters.Create(Scope);
  Parameters.StrictError := FNextArrowFunction.StrictParameterError;
  Parameters.IsSimple := Scope.HasSimpleParameters;
  CouldBeImmediatelyInvoked := FNextArrowFunction.CouldBeImmediatelyInvoked;
  FNextArrowFunction.Reset;
  { what was an expression becomes parameters }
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

{ = and its relatives, or => }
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
  { a name }
  if IsAssignableIdentifier(Expression) then
  begin
    if Expression.IsParenthesized then
      FExpressionScope.RecordDeclarationError(Location, TMessageTemplate.kInvalidDestructuringTarget);
    FExpressionScope.MarkIdentifierAsAssigned;
  end
  { a.b = 1 }
  else if Expression.IsProperty then
  begin
    FExpressionScope.RecordDeclarationError(Location, TMessageTemplate.kInvalidPropertyBindingPattern);
    FExpressionScope.ValidateAsExpression;
  end
  { [a, b] = c }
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
  { nothing that can be assigned to }
  else
    Expression := RewriteInvalidReferenceExpression(Expression, Start, Location.Stop,
      TMessageTemplate.kInvalidLhsInAssignment, IsLogicalAssignmentOp(Op));
  Consume(Op);
  OpPosition := Position;
  Right := ParseAssignmentExpression;
  if (Op = TToken.kAssign) or IsLogicalAssignmentOp(Op) then
  begin
    { a.b = function: it probably stays for long, so V8 makes it where it can
      stay }
    if Expression.IsProperty and Right.IsFunctionLiteral then
      TFunctionLiteral(Right).Pretenure := True;
    (* a = function(){...}() gives what is returned, not the function *)
    if Right.NodeType in [TNodeType.kCall, TNodeType.kCallNew] then
      FNames.RemoveLastFunction
    else
      FNames.Infer;
    { the function gets the name of what it is assigned to }
    SetFunctionNameFromIdentifier(Right, Expression);
  end
  else
    FNames.RemoveLastFunction;
  if Op = TToken.kAssign then
  begin
    { this.a = 1 in a constructor: makes room for the property }
    if Expression.IsProperty and (TProperty(Expression).Obj.NodeType = TNodeType.kThisExpression) then
      Inc(FFunctionState.ExpectedPropertyCount);
  end
  else
    { a += 1 cannot be a default value in a pattern }
    FExpressionScope.RecordPatternError(LocationFrom(Start), TMessageTemplate.kInvalidDestructuringTarget);
  Result := FNodes.NewAssignment(Op, Expression, Right, OpPosition);
end;

{ yield, yield value and yield* other }
function TParser.ParseYieldExpression: TExpression;
var
  Start: LongInt;
  Expression: TExpression;
  IsDelegating: Boolean;
begin
  Start := PeekPosition;
  FExpressionScope.RecordParameterInitializerError(FScanner.Following.Location, TMessageTemplate.kYieldInParameter);
  Consume(TToken.kYield);
  { the word may not be written with \u }
  if FScanner.Current.ContainsEscapes then
    ReportUnexpectedToken(TToken.kEscapedKeyword);
  CheckStackOverflow;
  Expression := nil;
  IsDelegating := False;
  { what comes in the next line is another statement }
  if not FScanner.HasLineTerminatorBeforeNext then
  begin
    IsDelegating := Check(TToken.kMul);
    { there need not be a value }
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

{ a ? b : c }
function TParser.ParseConditionalExpression: TExpression;
var
  Start: LongInt;
begin
  Start := PeekPosition;
  Result := ParseLogicalExpression;
  if Peek = TToken.kConditional then
    Result := ParseConditionalChainExpression(Result, Start);
end;

{ a ? b : c ? d : e and so on, in a loop, so that long ones do not need a deep
  stack }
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
    { in is allowed there }
    ThenExpression := ParseAssignmentExpressionWithIn(True);
    ElsePosition := PeekPosition;
    Expect(TToken.kColon);
    ElseOrCondition := ParseConditionalChainAssignmentExpression;
    { just one }
    if (Chain = nil) and (Peek <> TToken.kConditional) then
      Exit(TConditional.Create(Condition, ThenExpression, ElseOrCondition, ConditionPosition));
    if Chain = nil then
      Chain := TConditionalChain.Create(ConditionPosition);
    Chain.AddChainEntry(Condition, ThenExpression, ConditionPosition);
    if Peek <> TToken.kConditional then
      Break;
    { what came is no value but the next condition }
    Condition := ElseOrCondition;
    ConditionPosition := ElsePosition;
  end;
  Chain.ElseExpression := ElseOrCondition;
  Result := Chain;
end;

{ && || and ?? }
function TParser.ParseLogicalExpression: TExpression;
begin
  { ?? may not be mixed with && and || }
  Result := ParseBinaryExpression(6);
  if Peek in [TToken.kAnd, TToken.kOr] then
    Result := ParseBinaryContinuation(Result, 4, TokenPrecedence(Peek, FAcceptIn))
  else if Peek = TToken.kNullish then
    Result := ParseCoalesceExpression(Result);
end;

{ a ?? b ?? c }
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

{ the operators behind X, from the strongest to the weakest that is wanted }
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
      { a ** b ** c is a ** (b ** c), while all others go from left to right }
      if Op = TToken.kExp then
        Y := ParseBinaryExpression(Precedence1)
      else
        Y := ParseBinaryExpression(Precedence1 + 1);
      { there is no node for !=, as it is ! of == }
      if Op = TToken.kNotEq then
        X := TUnaryOperation.Create(TToken.kNot, TCompareOperation.Create(TToken.kEq, X, Y, Start), Start)
      else if Op = TToken.kNotEqStrict then
        X := TUnaryOperation.Create(TToken.kNot, TCompareOperation.Create(TToken.kEqStrict, X, Y, Start), Start)
      else if IsCompareOp(Op) then
        X := TCompareOperation.Create(Op, X, Y, Start)
      { constants are computed now }
      else if not ShortcutLiteralBinaryExpression(X, Y, Op, Start) and
        not CollapseNaryExpression(X, Y, Op, Start) then
        X := TBinaryOperation.Create(Op, X, Y, Start);
    end;
    Dec(Precedence1);
  until Precedence1 < Precedence;
  Result := X;
end;

{ with all operators that bind at least as strongly as Precedence }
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

{ 1 + 2 becomes 3 while parsing }
function TParser.ShortcutLiteralBinaryExpression(var X: TExpression; Y: TExpression; Op: TToken;
  APosition: LongInt): Boolean;
var
  A, B, Value: Double;
  Shift: LongInt;
begin
  Result := X.IsNumberLiteral and Y.IsNumberLiteral;
  { as at run time, so that nobody can see a difference }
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
          { only the lowest five bits count }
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

{ 'a' + 'b' becomes one string, whose parts are put together later }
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
  { the second operator of the same kind makes it a list }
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

{ -1 becomes a number, and !true a constant }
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

{ a.#b or a?.#b }
function IsPrivateReference(Expression: TExpression): Boolean;
begin
  if Expression.NodeType = TNodeType.kOptionalChain then
    Expression := TOptionalChain(Expression).Expression;
  Result := Expression.IsProperty and TProperty(Expression).IsPrivateReference;
end;

{ ! - + ~ typeof void delete ++ -- }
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
    { delete x is an error in strict code }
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
    { -a ** b could mean two things, so it is forbidden }
    if Peek = TToken.kExp then
    begin
      ReportMessageAt(TScriptLocation.Create(Start, PeekEndPosition),
        TMessageTemplate.kUnexpectedTokenUnaryExponentiation);
      Exit(FNodes.FailureExpression);
    end;
    Exit(BuildUnaryExpression(Result, Op, Start));
  end;
  { ++a and --a }
  if not IsValidReferenceExpression(Result) then
    Result := RewriteInvalidReferenceExpression(Result, ExpressionStart, EndPosition,
      TMessageTemplate.kInvalidLhsInPrefixOp, False)
  else if IsIdentifier(Result) then
    FExpressionScope.MarkIdentifierAsAssigned;
  Result := TCountOperation.Create(Op, True, Result, Position);
end;

{ await value }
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
  { await a ** b could mean two things, so it is forbidden }
  if Peek = TToken.kExp then
  begin
    ReportMessageAt(TScriptLocation.Create(Start, PeekEndPosition),
      TMessageTemplate.kUnexpectedTokenUnaryExponentiation);
    Exit(FNodes.FailureExpression);
  end;
  { the function stops here, so it needs a place to go on }
  Inc(FFunctionState.SuspendCount);
  Result := FNodes.NewAwait(Value, Start);
end;

{ an operator before a value, or a value }
function TParser.ParseUnaryExpression: TExpression;
begin
  if IsUnaryOrCountOp(Peek) then
    Result := ParseUnaryOrPrefixExpression
  else if (Peek = TToken.kAwait) and IsAwaitAllowed then
    Result := ParseAwaitExpression
  else
    Result := ParsePostfixExpression;
end;

{ a++ and a--, which have to be in the same line }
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

{ a value with all calls and properties behind it }
function TParser.ParseLeftHandSideExpression: TExpression;
begin
  Result := ParseMemberExpression;
  if IsPropertyOrCall(Peek) then
    Result := ParseLeftHandSideContinuation(Result);
end;

{ a call of eval may use all variables here, so none can be left out }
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

{ async(...) can be a call of a function with that name, or begin an arrow
  function }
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
  { it was one }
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
  { it was a call }
  begin
    Result := TCall.Create(Expression, Arguments, Start, HasSpread);
    Head.ValidateNoArrowHead;
    FNames.RemoveLastFunction;
  end;
  Snapshot.Finish;
  Head.Leave;
end;

{ . [ ( ?. and templates, one after the other }
function TParser.ParseLeftHandSideContinuation(Expression: TExpression): TExpression;
var
  HasOptional, IsOptional, IsArrowHead, HasSpread: Boolean;
  Start, EvalScopeInfoIndex: LongInt;
  Key: TExpression;
  Arguments: TExpressionList;
begin
  Result := Expression;
  { async(...) }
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
      { a?.b, a?.[b] and a?.(b) }
      TToken.kQuestionPeriod:
        begin
          { ?.?. makes no sense }
          if IsOptional then
          begin
            ReportUnexpectedToken(Peek);
            Exit(FNodes.FailureExpression);
          end;
          Consume(TToken.kQuestionPeriod);
          IsOptional := True;
          HasOptional := True;
          { [ or ( comes next, which is dealt with in the next round }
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
      { a call }
      TToken.kLeftParen:
        begin
          { the position is the one of the name that is called, if there is one }
          if IsCallable(FScanner.Current.Token) then
            Start := Position
          else
          begin
            Start := PeekPosition;
            { it is called at once, so it is compiled at once }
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
      { a?.b`text` is forbidden }
      if HasOptional then
      begin
        ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kOptionalChainingNoTemplate);
        Exit(FNodes.FailureExpression);
      end;
      Result := ParseTemplateLiteral(Result, Position, True);
    end;
    IsOptional := False;
  until not IsPropertyOrCall(Peek);
  { all of it is one chain, which ends at the first null }
  if HasOptional then
    Result := TOptionalChain.Create(Result);
end;

{ new a(b), new a and new.target }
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
  { new import(...) is forbidden, but new import.meta.a() is not }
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
  { with arguments }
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
  { without them, which is the same as () }
  Arguments.Clear;
  Result := TCallNew.Create(Result, Arguments, Start, False);
end;

{ a value and properties, but no calls }
function TParser.ParseMemberExpression: TExpression;
begin
  Result := ParseMemberExpressionContinuation(ParsePrimaryExpression);
end;

{ . [ and templates, one after the other }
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
          { the names help to find one for a function that is assigned }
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
      { a`text`: a call with the text }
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

{ import.meta and import(name, options) }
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
    { only modules have it }
    if not FInfo.IsModule then
    begin
      ReportMessage(TMessageTemplate.kImportMetaOutsideModule);
      Exit;
    end;
    Arguments.Clear;
    Exit(TCallRuntime.Create(TRuntimeFunctionId.kInlineGetImportMetaObject, Arguments, Start));
  end;
  { the statement is only allowed at the top of a module }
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

{ super.a, super[a] and super(...) }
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
  { only methods can use it }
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
      { super?.a makes no sense }
      if Peek = TToken.kQuestionPeriod then
      begin
        Consume(TToken.kQuestionPeriod);
        ReportMessage(TMessageTemplate.kOptionalChainingNoSuper);
        Exit;
      end;
      { the function needs to know the object that it belongs to }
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

{ super(...) needs the function itself, whose prototype is the class to call,
  and new.target }
function TParser.NewSuperCallReference(APosition: LongInt): TSuperCallReference;
var
  NewTarget, ThisFunction: TVariableProxy;
begin
  NewTarget := NewUnresolved(FStrings[TAstString.kDotNewTargetString], APosition);
  ThisFunction := NewUnresolved(FStrings[TAstString.kDotThisFunctionString], APosition);
  Result := TSuperCallReference.Create(NewTarget, ThisFunction, APosition);
end;

{ a word that only has a meaning behind new and a dot }
function TParser.ParseNewTargetExpression: TExpression;
var
  Start: LongInt;
begin
  Start := Position;
  Consume(TToken.kPeriod);
  ExpectContextualKeyword(FStrings[TAstString.kTargetString], 'new.target', Start);
  { there is none outside of functions }
  if not FScope.GetReceiverScope.IsFunctionScope then
  begin
    ReportMessage(TMessageTemplate.kUnexpectedNewTarget);
    Exit(FNodes.FailureExpression);
  end;
  Result := NewUnresolved(FStrings[TAstString.kDotNewTargetString], Start);
  TVariableProxy(Result).IsNewTarget := True;
end;

{ a template, and one with a function before it that gets the texts and the
  values }
function TParser.ParseTemplateLiteral(Tag: TExpression; Start: LongInt; IsTagged: Boolean): TExpression;
var
  Cooked, Raw: TAstStringList;
  Expressions, Arguments: TExpressionList;
  FirstPosition, ExpressionPosition: LongInt;
  Token: TToken;

  { one text between two values }
  procedure AddSpan;
  var
    IsValid: Boolean;
    RawText: TAstRawString;
  begin
    { a function may get texts that are not valid, as it can also look at how
      they are written }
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
  { a value, and then the next text }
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
  { a function gets an object with the texts, and then the values }
  if Tag <> nil then
  begin
    Arguments.Clear;
    Arguments.Add(TGetTemplateObject.Create(Cooked, Raw, FirstPosition));
    Arguments.AddAll(Expressions);
    Result := TCall.CreateTaggedTemplate(Tag, Arguments, FirstPosition);
  end
  { without values it is only a string }
  else if Cooked.Count = 1 then
    Result := TLiteral.CreateString(Cooked[0], FirstPosition)
  else
    Result := TTemplateLiteral.Create(Cooked, Expressions, FirstPosition);
end;

{ a function of V8 itself, which only tests may call }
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
  { -1: any number of arguments }
  else if (kRuntimeFunctions[Id].ArgumentCount <> -1) and
    (kRuntimeFunctions[Id].ArgumentCount <> Arguments.Count) then
    ReportMessage(TMessageTemplate.kRuntimeWrongNumArgs)
  else
    Result := TCallRuntime.Create(Id, Arguments, Start);
end;

{ --- arrays and objects --- }

{ what can be a value of an array or object, and also part of a pattern }
function TParser.ParsePossibleDestructuringSubPattern(Accumulation: PAccumulationScope): TExpression;
var
  Start: LongInt;
begin
  if Accumulation <> nil then
    Accumulation.Accumulate;
  Start := PeekPosition;
  Result := ParseAssignmentExpressionCoverGrammar;
  { something that can be assigned to }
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
    { a.b can be in the pattern of an assignment, but not of a declaration }
    begin
      FExpressionScope.RecordDeclarationError(LocationFrom(Start), TMessageTemplate.kInvalidPropertyBindingPattern);
      if Accumulation <> nil then
        Accumulation.ValidateExpression;
    end;
  end
  else if Result.IsParenthesized or not Result.IsPattern and not Result.IsAssignment then
    FExpressionScope.RecordPatternError(LocationFrom(Start), TMessageTemplate.kInvalidDestructuringTarget);
end;

{ [a, , ...b] }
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
    { nothing between two commas is a hole }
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
      { for a pattern there is no default value behind ..., and nothing else
        either }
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
      { there was an error }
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

{ the name of a property or member, with all that can come before it }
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
  { async a() or something that is called async }
  if Check(TToken.kAsync) then
  begin
    Token := Peek;
    { it was the name itself }
    if (Token <> TToken.kMul) and Info.ParseKindFromToken(Token) or FScanner.HasLineTerminatorBeforeNext then
      Exit(TakeAsName);
    if FScanner.Current.ContainsEscapes then
      ReportUnexpectedToken(TToken.kEscapedKeyword);
    Info.FunctionFlags := [TParseFunctionFlag.kIsAsync];
    Info.Kind := TParsePropertyKind.kMethod;
  end;
  { a generator }
  if Check(TToken.kMul) then
  begin
    Include(Info.FunctionFlags, TParseFunctionFlag.kIsGenerator);
    Info.Kind := TParsePropertyKind.kMethod;
  end;
  { get a() or something that is called get }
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
    { #a }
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
    { '1' and 1 are the same name }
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
    { 1.50 is the name 1.5 }
    TToken.kNumber:
      begin
        Consume(TToken.kNumber);
        Info.Name := FStrings.GetString(UnicodeString(NumberToEcmaString(FScanner.DoubleValue)));
        IsArrayIndex := Info.Name.AsArrayIndex(Index);
      end;
    { 1n is the name 1 }
    TToken.kBigInt:
      begin
        Consume(TToken.kBigInt);
        Info.Name := FStrings.GetString(BigIntLiteralToDecimal(FScanner.BigIntLiteral));
        IsArrayIndex := Info.Name.AsArrayIndex(Index);
      end;
    { [a]: the name is computed }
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
    { ...a }
    if (Peek = TToken.kEllipsis) and (Info.Kind = TParsePropertyKind.kNotSet) then
    begin
      Info.Name := nil;
      Consume(TToken.kEllipsis);
      SavedAcceptIn := FAcceptIn;
      FAcceptIn := True;
      Start := PeekPosition;
      Result := ParsePossibleDestructuringSubPattern(Info.AccumulationScope);
      Info.Kind := TParsePropertyKind.kSpread;
      { behind it there can only be a name, if it is a pattern }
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
  { what comes behind the name says what it is }
  if Info.Kind = TParsePropertyKind.kNotSet then
    Info.ParseKindFromToken(Peek);
  FNames.PushLiteralName(Info.Name);
  { V8 has places for numbers that need no name }
  if IsArrayIndex then
    Result := FNodes.NewNumberLiteral(Index, Start)
  else
    Result := TLiteral.CreateString(Info.Name, Start);
end;

{ the kind of function for a method }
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

{ one property of an object, or of a pattern that looks like one }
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
    { patterns have no methods }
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
  { now it is known what it is }
  case Info.Kind of
    { ...a }
    TParsePropertyKind.kSpread:
      begin
        Info.IsComputedName := True;
        Info.IsRest := True;
        Result := TObjectLiteralProperty.Create(TLiteral.CreateOddball(TLiteralType.kTheHole, kNoSourcePosition),
          NameExpression, TObjectLiteralPropertyKind.SPREAD, True);
      end;
    { a: value }
    TParsePropertyKind.kValue:
      begin
        { only this way of writing it sets the prototype, and only once }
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
          { a = value is only right in a pattern }
          FExpressionScope.RecordExpressionError(LocationFrom(NextLocation.Start),
            TMessageTemplate.kInvalidCoverInitializedName);
        end;
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.COMPUTED, False);
        SetFunctionNameFromProperty(Result, Name);
      end;
    { a() with a body }
    TParsePropertyKind.kMethod:
      begin
        Value := ParseMethod(MethodKindFor(False, Info.FunctionFlags));
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.COMPUTED,
          Info.IsComputedName);
        SetFunctionNameFromProperty(Result, Name);
      end;
    { get a() with a body }
    TParsePropertyKind.kAccessorGetter:
      begin
        Value := ParseMethod(TFunctionKind.kGetterFunction);
        Result := TObjectLiteralProperty.Create(NameExpression, Value, TObjectLiteralPropertyKind.GETTER,
          Info.IsComputedName);
        SetFunctionNameFromProperty(Result, Name, FStrings[TAstString.kGetSpaceString]);
      end;
    { set a(b) with a body }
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

{ an object, or a pattern that looks like one }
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
    { from the first name on that is computed, nothing can be prepared }
    if Info.IsComputedName then
      HasComputedNames := True;
    if Info.IsRest then
      HasRestProperty := True;
    if not Each.IsPrototype and not HasComputedNames then
      Inc(BoilerplateCount);
    Properties.Add(Each);
    { a comma at the end is allowed }
    if Peek <> TToken.kRightBrace then
      Expect(TToken.kComma);
    { a function in it now gets its name }
    FNames.Infer;
    FNames.Leave(Mark);
  end;
  FObjectLiteralScope := SavedObjectLiteralScope;
  HomeObject := nil;
  { a method uses super }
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
  { of two properties with the same name only the last one is stored }
  TObjectLiteral(Result).CalculateEmitStore;
end;
