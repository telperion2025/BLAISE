{ TParser: loops }

{ do body while (condition) }
function TParser.ParseDoWhileStatement(Labels, OwnLabels: PAstStringList): TStatement;
var
  Loop: TDoWhileStatement;
  Target: TJumpTarget;
  Body: TStatement;
  Condition: TExpression;
begin
  { variables may be assigned to in the round before }
  Inc(FFunctionState.LoopNestingDepth);
  Loop := TDoWhileStatement.Create(PeekPosition);
  { break and continue can go to it }
  EnterTarget(Target, Loop, Labels, OwnLabels, True);
  Consume(TToken.kDo);
  { loops can be in loops }
  CheckStackOverflow;
  Body := ParseStatement(nil);
  Expect(TToken.kWhile);
  Expect(TToken.kLeftParen);
  Condition := ParseExpression;
  Expect(TToken.kRightParen);
  { here it may be missing, even on the same line }
  Check(TToken.kSemicolon);
  Loop.Initialize(Condition, Body);
  LeaveTarget(Target);
  Dec(FFunctionState.LoopNestingDepth);
  Result := Loop;
end;

{ while (condition) body }
function TParser.ParseWhileStatement(Labels, OwnLabels: PAstStringList): TStatement;
var
  Loop: TWhileStatement;
  Target: TJumpTarget;
  Condition: TExpression;
begin
  Inc(FFunctionState.LoopNestingDepth);
  Loop := TWhileStatement.Create(PeekPosition);
  EnterTarget(Target, Loop, Labels, OwnLabels, True);
  Consume(TToken.kWhile);
  Expect(TToken.kLeftParen);
  Condition := ParseExpression;
  Expect(TToken.kRightParen);
  Loop.Initialize(Condition, ParseStatement(nil));
  LeaveTarget(Target);
  Dec(FFunctionState.LoopNestingDepth);
  Result := Loop;
end;

{ is it for in, for of, or neither? Takes the word }
function TParser.CheckInOrOf(var Mode: TVisitMode): Boolean;
begin
  Result := True;
  if Check(TToken.kIn) then
    Mode := TVisitMode.ENUMERATE
  else if CheckContextualKeyword(TToken.kOf) then
    Mode := TVisitMode.ITERATE
  else
    Result := False;
end;

{ the same without taking it }
function TParser.PeekInOrOf: Boolean;
begin
  Result := (Peek = TToken.kIn) or PeekContextualKeyword(TToken.kOf);
end;

{ names that are declared are collected on the way }
procedure StartForInfo(out Info: TForInfo; Mode: TVisitMode);
begin
  Info.BoundNames.Clear;
  Info.Mode := Mode;
  Info.Position := kNoSourcePosition;
end;

{ --- for --- }

{ for in all its forms }
function TParser.ParseForStatement(Labels, OwnLabels: PAstStringList): TStatement;
begin
  Inc(FFunctionState.LoopNestingDepth);
  Result := ParseForStatementWithin(Labels, OwnLabels);
  Dec(FFunctionState.LoopNestingDepth);
end;

{ what is within the brackets decides which one it is }
function TParser.ParseForStatementWithin(Labels, OwnLabels: PAstStringList): TStatement;
var
  Start, InitStart: LongInt;
  Info: TForInfo;
  StartsWithLet, StartsWithUsing, IsForEach: Boolean;
  SavedScope: TScope;
  Expression, Condition: TExpression;
  Init, NextStatement, Body: TStatement;
  Loop: TForStatement;
begin
  Start := PeekPosition;
  StartForInfo(Info, TVisitMode.ENUMERATE);
  Consume(TToken.kFor);
  Expect(TToken.kLeftParen);
  StartsWithLet := Peek = TToken.kLet;
  StartsWithUsing := StartsWithUsingOrAwaitUsing;
  { let, const and using have a scope of their own }
  if (Peek = TToken.kConst) or StartsWithLet and IsNextLetKeyword or StartsWithUsing then
  begin
    SavedScope := FScope;
    FScope := NewScope(TScopeType.BLOCK_SCOPE);
    Result := ParseForWithLexicalDeclarations(Info, Start, StartsWithUsing, Labels, OwnLabels);
    FScope := SavedScope;
    Exit;
  end;
  Init := nil;
  { var belongs to the function }
  if Peek = TToken.kVar then
  begin
    ParseVariableDeclarations(TVariableDeclarationContext.kForStatement, Info.ParsingResult, @Info.BoundNames);
    Info.Position := Position;
    if CheckInOrOf(Info.Mode) then
      Exit(ParseForEachStatementWithDeclarations(Start, Info, Labels, OwnLabels, FScope));
    Init := BuildInitializationBlock(Info.ParsingResult);
  end
  { an expression, or what gets the values in for in and for of }
  else if Peek <> TToken.kSemicolon then
  begin
    InitStart := PeekPosition;
    Expression := ParseForInitializer(Info, StartsWithLet, IsForEach);
    if Expression = nil then
      Exit(nil);
    if IsForEach then
      Exit(ParseForEachStatementWithoutDeclarations(Start, Expression, Info, Labels, OwnLabels));
    Init := TExpressionStatement.Create(Expression, InitStart);
  end;
  { for (;;) }
  Expect(TToken.kSemicolon);
  Loop := ParseStandardForLoop(Start, Labels, OwnLabels, Condition, NextStatement, Body);
  if HasError then
    Exit(nil);
  Loop.Initialize(Init, Condition, NextStatement, Body);
  Result := Loop;
end;

{ what comes first in the brackets, without a declaration }
function TParser.ParseForInitializer(var Info: TForInfo; StartsWithLet: Boolean; out IsForEach: Boolean): TExpression;
var
  Location: TScriptLocation;
  Within: TExpressionScope;
  SavedAcceptIn, IsAsyncName: Boolean;
  Stop: LongInt;
begin
  Location := FScanner.Following.Location;
  Within.EnterExpression(Self);
  SavedAcceptIn := FAcceptIn;
  { the in must be left for the loop }
  FAcceptIn := False;
  Result := ParseExpressionCoverGrammar;
  FAcceptIn := SavedAcceptIn;
  (* for (async of ...)  could be the beginning of  for (async of => {};;) *)
  IsAsyncName := (FScanner.Current.Token = TToken.kAsync) and not FScanner.Current.ContainsEscapes;
  Stop := EndPosition;
  IsForEach := CheckInOrOf(Info.Mode);
  { only an expression }
  if not IsForEach then
    Within.ValidateExpression
  { for (let of ...) is forbidden, as it is too confusing }
  else if (StartsWithLet or IsAsyncName) and (Info.Mode = TVisitMode.ITERATE) then
  begin
    if StartsWithLet then
      ReportMessageAt(Location, TMessageTemplate.kForOfLet)
    else
      ReportMessageAt(Location, TMessageTemplate.kForOfAsync);
    Result := nil;
  end
  { for ([a, b] of c) }
  else if Result.IsPattern then
    Within.ValidatePattern(Result, Location.Start, Stop)
  else
    Result := Within.ValidateAndRewriteReference(Result, Location.Start, Stop);
  Within.Leave;
end;

{ for (let ... }
function TParser.ParseForWithLexicalDeclarations(var Info: TForInfo; StatementPosition: LongInt; WithUsing: Boolean;
  Labels, OwnLabels: PAstStringList): TStatement;
var
  ForScope, InnerBlockScope: TScope;
  HadFunctionOrEval: Boolean;
  Init: TStatement;
begin
  ForScope := FScope;
  ForScope.StartPosition := Position;
  { is there a function in the loop, which may keep the variables of one round? }
  HadFunctionOrEval := FFunctionState.ContainsFunctionOrEval;
  FFunctionState.ContainsFunctionOrEval := False;
  InnerBlockScope := NewScope(TScopeType.BLOCK_SCOPE);
  InnerBlockScope.StartPosition := EndPosition;
  FScope := InnerBlockScope;
  ParseVariableDeclarations(TVariableDeclarationContext.kForStatement, Info.ParsingResult, @Info.BoundNames);
  FScope := ForScope;
  Info.Position := Position;
  if CheckInOrOf(Info.Mode) then
  begin
    ForScope.IsHidden := True;
    { for (using a in b) is forbidden }
    if WithUsing and (Info.Mode = TVisitMode.ENUMERATE) then
      ReportMessage(TMessageTemplate.kInvalidUsingInForInLoop);
    Result := ParseForEachStatementWithDeclarations(StatementPosition, Info, Labels, OwnLabels, InnerBlockScope);
  end
  else
  begin
    Expect(TToken.kSemicolon);
    FScope := InnerBlockScope;
    Init := BuildInitializationBlock(Info.ParsingResult);
    Result := ParseStandardForLoopWithLexicalDeclarations(StatementPosition, Init, Info, Labels, OwnLabels);
    FScope := ForScope;
    ForScope.FinalizeBlockScope;
  end;
  { as it was before }
  if HadFunctionOrEval then
    FFunctionState.ContainsFunctionOrEval := True;
end;

{ condition, step and body of a loop with ; }
function TParser.ParseStandardForLoop(StatementPosition: LongInt; Labels, OwnLabels: PAstStringList;
  out Condition: TExpression; out NextStatement, Body: TStatement): TForStatement;
var
  Target: TJumpTarget;
  Expression: TExpression;
begin
  Condition := nil;
  NextStatement := nil;
  CheckStackOverflow;
  Result := TForStatement.Create(StatementPosition);
  EnterTarget(Target, Result, Labels, OwnLabels, True);
  { all three parts may be missing }
  if Peek <> TToken.kSemicolon then
    Condition := ParseExpression;
  Expect(TToken.kSemicolon);
  if Peek <> TToken.kRightParen then
  begin
    Expression := ParseExpression;
    NextStatement := TExpressionStatement.Create(Expression, Expression.Position);
  end;
  Expect(TToken.kRightParen);
  Body := ParseStatement(nil);
  LeaveTarget(Target);
end;

{ for (let i = 0; ...; ...) }
function TParser.ParseStandardForLoopWithLexicalDeclarations(StatementPosition: LongInt; Init: TStatement;
  var Info: TForInfo; Labels, OwnLabels: PAstStringList): TStatement;
var
  OuterScope, InnerScope: TScope;
  Loop: TForStatement;
  Condition: TExpression;
  NextStatement, Body: TStatement;
  Block: TBlock;
begin
  OuterScope := FScope;
  InnerScope := NewScope(TScopeType.BLOCK_SCOPE);
  FScope := InnerScope;
  InnerScope.StartPosition := Position;
  Loop := ParseStandardForLoop(StatementPosition, Labels, OwnLabels, Condition, NextStatement, Body);
  FScope := OuterScope;
  if HasError then
    Exit(nil);
  InnerScope.EndPosition := EndPosition;
  OuterScope.EndPosition := EndPosition;
  { a function may keep the variables, so that each round needs its own }
  if (Info.BoundNames.Count > 0) and FFunctionState.ContainsFunctionOrEval then
  begin
    OuterScope.IsHidden := True;
    Exit(DesugarLexicalBindingsInForStatement(Loop, Init, Condition, NextStatement, Body, InnerScope, Info));
  end;
  { without functions nobody sees that all rounds share the variables }
  InnerScope.FinalizeBlockScope;
  OuterScope := OuterScope.FinalizeBlockScope;
  if OuterScope = nil then
  begin
    Loop.Initialize(Init, Condition, NextStatement, Body);
    Exit(Loop);
  end;
  (* { let x = 1; for (; x < 10; x++) ... } *)
  Block := TBlock.Create(False);
  Block.Statements.Add(Init);
  Block.Statements.Add(Loop);
  Block.Scope := OuterScope;
  Loop.Initialize(nil, Condition, NextStatement, Body);
  Result := Block;
end;

{ --- for in and for of --- }

const
  kVisitModeNames: array[TVisitMode] of UnicodeString = ('for-in', 'for-of');

{ both kinds have the same parts }
function NewForEachStatement(Mode: TVisitMode; Position: LongInt): TForEachStatement;
begin
  if Mode = TVisitMode.ENUMERATE then
    Result := TForInStatement.Create(Position)
  else
    Result := TForOfStatement.Create(Position, False);
end;

{ for (var a in b) and for (let a of b) }
function TParser.ParseForEachStatementWithDeclarations(StatementPosition: LongInt; var Info: TForInfo;
  Labels, OwnLabels: PAstStringList; InnerBlockScope: TScope): TStatement;
var
  IsLexical: Boolean;
  InitBlock, BodyBlock: TBlock;
  Loop: TForEachStatement;
  Target: TJumpTarget;
  OuterScope, SubjectScope: TScope;
  Subject, Each: TExpression;
  Body: TStatement;
begin
  { only one variable }
  if Info.ParsingResult.Declarations.Count <> 1 then
  begin
    ReportMessageAt(Info.ParsingResult.BindingsLocation, TMessageTemplate.kForInOfLoopMultiBindings,
      kVisitModeNames[Info.Mode]);
    Exit(nil);
  end;
  IsLexical := IsLexicalVariableMode(Info.ParsingResult.Mode);
  { for (var x = 1 in y)  is allowed in sloppy mode, as it always was }
  if Info.ParsingResult.FirstInitializerLocation.IsValid and (IsStrict or (Info.Mode = TVisitMode.ITERATE) or
    IsLexical or not IsIdentifier(Info.ParsingResult.Declarations[0].Pattern)) then
  begin
    ReportMessageAt(Info.ParsingResult.FirstInitializerLocation, TMessageTemplate.kForInOfLoopInitializer,
      kVisitModeNames[Info.Mode]);
    Exit(nil);
  end;
  InitBlock := RewriteForVarInLegacy(Info);
  Loop := NewForEachStatement(Info.Mode, StatementPosition);
  EnterTarget(Target, Loop, Labels, OwnLabels, True);
  { the names in the brackets can be seen by what is gone through, but have no
    value yet }
  OuterScope := FScope;
  SubjectScope := NewScope(TScopeType.BLOCK_SCOPE);
  SubjectScope.StartPosition := Position;
  SubjectScope.IsHidden := True;
  FScope := SubjectScope;
  if Info.Mode = TVisitMode.ITERATE then
    Subject := ParseAssignmentExpressionWithIn(True)
  else
    Subject := ParseExpression;
  FScope := OuterScope;
  SubjectScope.EndPosition := EndPosition;
  Expect(TToken.kRightParen);

  { the body, with the variables of the loop }
  FScope := InnerBlockScope;
  Body := ParseStatement(nil);
  DesugarBindingInForEachStatement(Info, BodyBlock, Each);
  BodyBlock.Statements.Add(Body);
  { let and const are new in each round }
  if IsLexical then
  begin
    InnerBlockScope.EndPosition := EndPosition;
    BodyBlock.Scope := InnerBlockScope.FinalizeBlockScope;
  end;
  FScope := OuterScope;
  Loop.Initialize(Each, Subject, BodyBlock, SubjectScope);
  LeaveTarget(Target);

  InitBlock := CreateForEachStatementTDZ(InitBlock, Info);
  if InitBlock = nil then
    Exit(Loop);
  InitBlock.Statements.Add(Loop);
  { the scope around the loop goes away if nobody needs it }
  if IsLexical then
  begin
    FScope.EndPosition := EndPosition;
    InitBlock.Scope := FScope.FinalizeBlockScope;
  end;
  Result := InitBlock;
end;

{ for (a in b) and for (a.b of c) }
function TParser.ParseForEachStatementWithoutDeclarations(StatementPosition: LongInt; Each: TExpression;
  const Info: TForInfo; Labels, OwnLabels: PAstStringList): TStatement;
var
  Loop: TForEachStatement;
  Target: TJumpTarget;
  Subject: TExpression;
  Body: TStatement;
begin
  Loop := NewForEachStatement(Info.Mode, StatementPosition);
  EnterTarget(Target, Loop, Labels, OwnLabels, True);
  if Info.Mode = TVisitMode.ITERATE then
    Subject := ParseAssignmentExpressionWithIn(True)
  else
    Subject := ParseExpression;
  Expect(TToken.kRightParen);
  Body := ParseStatement(nil);
  LeaveTarget(Target);
  if HasError then
    Exit(nil);
  Loop.Initialize(Each, Subject, Body, nil);
  Result := Loop;
end;

{ for await (a of b), in async functions }
function TParser.ParseForAwaitStatement(Labels, OwnLabels: PAstStringList): TStatement;
var
  Loop: TForOfStatement;
  Target: TJumpTarget;
  SavedScope: TScope;
  Start: LongInt;
begin
  Inc(FFunctionState.LoopNestingDepth);
  Start := PeekPosition;
  SavedScope := FScope;
  FScope := NewScope(TScopeType.BLOCK_SCOPE);
  Expect(TToken.kFor);
  Expect(TToken.kAwait);
  Expect(TToken.kLeftParen);
  FScope.StartPosition := Position;
  FScope.IsHidden := True;
  Loop := TForOfStatement.Create(Start, True);
  { it waits for next and for return }
  Inc(FFunctionState.SuspendCount, 2);
  EnterTarget(Target, Loop, Labels, OwnLabels, True);
  Result := ParseForAwaitStatementWithin(Loop);
  LeaveTarget(Target);
  FScope := SavedScope;
  Dec(FFunctionState.LoopNestingDepth);
end;

{ what comes before of }
function TParser.ParseForAwaitHead(var Info: TForInfo; out Each: TExpression; out HasDeclarations: Boolean): Boolean;
var
  StartsWithLet: Boolean;
  Start: LongInt;
  Within: TExpressionScope;
begin
  Each := nil;
  Result := False;
  StartsWithLet := Peek = TToken.kLet;
  HasDeclarations := (Peek in [TToken.kVar, TToken.kConst]) or StartsWithLet and IsNextLetKeyword or
    StartsWithUsingOrAwaitUsing;
  { with a declaration }
  if HasDeclarations then
  begin
    ParseVariableDeclarations(TVariableDeclarationContext.kForStatement, Info.ParsingResult, @Info.BoundNames);
    Info.Position := Position;
    { the same rules as without await }
    if Info.ParsingResult.Declarations.Count <> 1 then
      ReportMessageAt(Info.ParsingResult.BindingsLocation, TMessageTemplate.kForInOfLoopMultiBindings,
        'for-await-of')
    else if Info.ParsingResult.FirstInitializerLocation.IsValid then
      ReportMessageAt(Info.ParsingResult.FirstInitializerLocation, TMessageTemplate.kForInOfLoopInitializer,
        'for-await-of')
    else
      Result := True;
    Exit;
  end;
  if StartsWithLet then
  begin
    ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kForOfLet);
    Exit;
  end;
  { something that can be assigned to }
  Start := PeekPosition;
  Within.EnterExpression(Self);
  Each := ParseLeftHandSideExpression;
  if Each.IsPattern then
    Within.ValidatePattern(Each, Start, EndPosition)
  else
    Each := Within.ValidateAndRewriteReference(Each, Start, EndPosition);
  Within.Leave;
  Result := True;
end;

{ the loop, once its scope is there }
function TParser.ParseForAwaitStatementWithin(Loop: TForOfStatement): TStatement;
var
  Info: TForInfo;
  ForScope, InnerBlockScope, SubjectScope: TScope;
  Each, Subject: TExpression;
  HasDeclarations, IsGood: Boolean;
  Body: TStatement;
  BodyBlock, InitBlock: TBlock;
begin
  StartForInfo(Info, TVisitMode.ITERATE);
  ForScope := FScope;
  InnerBlockScope := NewScope(TScopeType.BLOCK_SCOPE);
  InnerBlockScope.StartPosition := PeekPosition;
  FScope := InnerBlockScope;
  IsGood := ParseForAwaitHead(Info, Each, HasDeclarations);
  FScope := ForScope;
  if not IsGood then
    Exit(nil);
  ExpectContextualKeyword(TToken.kOf);

  { what is gone through }
  SubjectScope := NewScope(TScopeType.BLOCK_SCOPE);
  SubjectScope.StartPosition := Position;
  SubjectScope.IsHidden := True;
  FScope := SubjectScope;
  Subject := ParseAssignmentExpressionWithIn(True);
  SubjectScope.EndPosition := EndPosition;
  FScope := ForScope;
  Expect(TToken.kRightParen);

  { the body, with the variables of the loop }
  FScope := InnerBlockScope;
  Body := ParseStatement(nil);
  InnerBlockScope.EndPosition := EndPosition;
  if HasDeclarations then
  begin
    DesugarBindingInForEachStatement(Info, BodyBlock, Each);
    BodyBlock.Statements.Add(Body);
    BodyBlock.Scope := InnerBlockScope.FinalizeBlockScope;
    Body := BodyBlock;
  end
  else
    InnerBlockScope.FinalizeBlockScope;
  FScope := ForScope;
  Loop.Initialize(Each, Subject, Body, SubjectScope);

  { without variables only the loop is left }
  if not HasDeclarations then
  begin
    ForScope.FinalizeBlockScope;
    Exit(Loop);
  end;
  InitBlock := CreateForEachStatementTDZ(nil, Info);
  ForScope.EndPosition := EndPosition;
  ForScope := ForScope.FinalizeBlockScope;
  if InitBlock = nil then
    Exit(Loop);
  InitBlock.Statements.Add(Loop);
  InitBlock.Scope := ForScope;
  Result := InitBlock;
end;

{ --- what loops are made into --- }

{ for (var x = 1 in y)  is  x = 1; for (var x in y) }
function TParser.RewriteForVarInLegacy(const Info: TForInfo): TBlock;
var
  Pair: TDeclarationPair;
begin
  Pair := Info.ParsingResult.Declarations[0];
  { only for var, and only if there is a value }
  if IsLexicalVariableMode(Info.ParsingResult.Mode) or (Pair.Initializer = nil) or
    not Pair.Pattern.IsVariableProxy then
    Exit(nil);
  Result := IgnoreCompletion(TExpressionStatement.Create(FNodes.NewAssignment(TToken.kAssign,
    NewUnresolved(TVariableProxy(Pair.Pattern).Name, Position), Pair.Initializer, Pair.ValuePosition),
    kNoSourcePosition));
end;

(* for (let x of y) ...  is  for (.for of y) { let x = .for; ... } *)
procedure TParser.DesugarBindingInForEachStatement(var Info: TForInfo; out BodyBlock: TBlock; out Each: TExpression);
var
  Temporary: TVariable;
  Pair: TDeclarationPair;
  Statements: TStatementList;
begin
  { a variable that no script can see }
  Temporary := NewTemporary(TAstString.kDotForString);
  Pair := Info.ParsingResult.Declarations[0];
  Pair.Initializer := TVariableProxy.Create(Temporary, Info.Position);
  Statements.Clear;
  InitializeVariables(Statements, Pair);
  BodyBlock := TBlock.Create(False);
  BodyBlock.Statements.Add(TBlock.Create(True, Statements));
  Each := TVariableProxy.Create(Temporary, Info.Position);
end;

{ for (let x of x)  is an error when it runs: the second x is the first one, which has no value yet }
function TParser.CreateForEachStatementTDZ(InitBlock: TBlock; const Info: TForInfo): TBlock;
var
  I: LongInt;
begin
  Result := InitBlock;
  if not IsLexicalVariableMode(Info.ParsingResult.Mode) then
    Exit;
  Result := TBlock.Create(False);
  for I := 0 to Info.BoundNames.Count - 1 do
    DeclareBoundVariable(Info.BoundNames[I], TVariableMode.kLet, kNoSourcePosition).Variable.InitializerPosition :=
      Position;
end;

{ Each round has its own variables, as functions can keep them:
    for (let x = i; cond; next) body
  becomes
    [let x = i;
     .x = x;
     .first = 1;
     undefined;
     outer: for (;;) [
       [let x = .x;
        if (.first == 1) .first = 0; else next;
        .flag = 1;
        if (!cond) break;]
       for (; .flag == 1; .flag = 0, .x = x) body
       if (.flag == 1) break; ] ]
  where [ and ] are the blocks. A continue in body goes on with .flag = 0, a break does not }
function TParser.DesugarLexicalBindingsInForStatement(Loop: TForStatement; Init: TStatement; Condition: TExpression;
  NextStatement, Body: TStatement; InnerScope: TScope; const Info: TForInfo): TStatement;
var
  Temporaries, InnerVariables: TZoneList<TVariable>;
  OuterBlock, InnerBlock, IgnoreBlock: TBlock;
  First, Flag: TVariable;
  OuterLoop: TForStatement;
  Proxy: TVariableProxy;
  CompoundNext, FlagCondition: TExpression;
  SavedScope: TScope;
  Mode: TVariableMode;
  I, InnerPosition: LongInt;

  { target = value }
  function Assign(Op: TToken; Target, Value: TExpression): TStatement;
  begin
    Result := TExpressionStatement.Create(FNodes.NewAssignment(Op, Target, Value, kNoSourcePosition),
      kNoSourcePosition);
  end;

  function AssignNumber(Variable: TVariable; Value: LongInt): TStatement;
  begin
    Result := Assign(TToken.kAssign, TVariableProxy.Create(Variable), TLiteral.CreateSmi(Value, kNoSourcePosition));
  end;

  function IsOne(Variable: TVariable): TExpression;
  begin
    Result := TCompareOperation.Create(TToken.kEq, TVariableProxy.Create(Variable),
      TLiteral.CreateSmi(1, kNoSourcePosition), kNoSourcePosition);
  end;

{ with the names of the comment above }
begin
  Temporaries.Clear;
  InnerVariables.Clear;
  OuterBlock := TBlock.Create(False);
  OuterBlock.Statements.Add(Init);
  { .x = x, for each variable }
  for I := 0 to Info.BoundNames.Count - 1 do
  begin
    Proxy := NewUnresolved(Info.BoundNames[I], Position);
    Temporaries.Add(NewTemporary(TAstString.kDotForString));
    OuterBlock.Statements.Add(Assign(TToken.kAssign, TVariableProxy.Create(Temporaries.Last), Proxy));
  end;
  { .first is only needed if there is a step }
  First := nil;
  if NextStatement <> nil then
  begin
    First := NewTemporary(TAstString.kDotForString);
    OuterBlock.Statements.Add(AssignNumber(First, 1));
  end;
  { the value of all, if the loop has none }
  OuterBlock.Statements.Add(TExpressionStatement.Create(FNodes.NewUndefinedLiteral(kNoSourcePosition),
    kNoSourcePosition));
  OuterLoop := TForStatement.Create(kNoSourcePosition);
  OuterBlock.Statements.Add(OuterLoop);
  OuterBlock.Scope := FScope;

  { what is done in each round }
  InnerBlock := TBlock.Create(False);
  SavedScope := FScope;
  FScope := InnerScope;
  IgnoreBlock := TBlock.Create(True);
  Mode := Info.ParsingResult.Mode;
  { only the outer one is disposed of }
  if Mode in [TVariableMode.kUsing, TVariableMode.kAwaitUsing] then
    Mode := TVariableMode.kConst;
  for I := 0 to Info.BoundNames.Count - 1 do
  begin
    Proxy := DeclareBoundVariable(Info.BoundNames[I], Mode, kNoSourcePosition);
    InnerVariables.Add(Proxy.Variable);
    Proxy.Variable.InitializerPosition := Info.ParsingResult.DeclarationPosition;
    IgnoreBlock.Statements.Add(Assign(TToken.kInit, Proxy, TVariableProxy.Create(Temporaries[I])));
  end;
  { the step comes before the round and not behind it, as it works with the new
    variables }
  if NextStatement <> nil then
    IgnoreBlock.Statements.Add(TIfStatement.Create(IsOne(First), AssignNumber(First, 0), NextStatement,
      kNoSourcePosition));
  Flag := NewTemporary(TAstString.kDotForString);
  IgnoreBlock.Statements.Add(AssignNumber(Flag, 1));
  { without a condition it goes on forever }
  if Condition <> nil then
    IgnoreBlock.Statements.Add(TIfStatement.Create(Condition, FNodes.EmptyStatement,
      TBreakStatement.Create(OuterLoop, kNoSourcePosition), Condition.Position));
  InnerBlock.Statements.Add(IgnoreBlock);

  { the inner loop runs once }
  FlagCondition := IsOne(Flag);
  CompoundNext := FNodes.NewAssignment(TToken.kAssign, TVariableProxy.Create(Flag),
    TLiteral.CreateSmi(0, kNoSourcePosition), kNoSourcePosition);
  InnerPosition := Position;
  { at the end of the round the values are kept for the next }
  for I := 0 to Info.BoundNames.Count - 1 do
    CompoundNext := TBinaryOperation.Create(TToken.kComma, CompoundNext, FNodes.NewAssignment(TToken.kAssign,
      TVariableProxy.Create(Temporaries[I]), TVariableProxy.Create(InnerVariables[I], InnerPosition),
      kNoSourcePosition), kNoSourcePosition);
  Loop.Initialize(nil, FlagCondition, TExpressionStatement.Create(CompoundNext, kNoSourcePosition), Body);
  InnerBlock.Statements.Add(Loop);
  InnerBlock.Statements.Add(IgnoreCompletion(TIfStatement.Create(IsOne(Flag),
    TBreakStatement.Create(OuterLoop, kNoSourcePosition), FNodes.EmptyStatement, kNoSourcePosition)));
  InnerBlock.Scope := InnerScope;
  FScope := SavedScope;
  OuterLoop.Initialize(nil, nil, nil, InnerBlock);
  Result := OuterBlock;
end;
