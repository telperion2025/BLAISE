{ TParser: statements and declarations }

{ a statement whose value does not count for the script, such as a declaration }
function TParser.IgnoreCompletion(Statement: TStatement): TBlock;
begin
  Result := TBlock.Create(True);
  Result.Statements.Add(Statement);
end;

{ all statements up to EndToken }
procedure TParser.ParseStatementList(var Body: TStatementList; EndToken: TToken);
var
  Location: TScriptLocation;
  Statement: TStatement;
  IsUseStrict: Boolean;
begin
  { first the directives, which are strings }
  while Peek = TToken.kString do
  begin
    Location := FScanner.Following.Location;
    IsUseStrict := FScanner.NextLiteralExactlyEquals('use strict');
    Statement := ParseStatementListItem;
    if Statement = nil then
      Exit;
    Body.Add(Statement);
    if not IsStringLiteral(Statement) then
      Break;
    if IsUseStrict then
    { a function may say it only if its parameters are plain names }
    begin
      RaiseLanguageMode(TLanguageMode.kStrict);
      if not FScope.HasSimpleParameters then
      begin
        ReportMessageAt(Location, TMessageTemplate.kIllegalLanguageModeDirective, 'use strict');
        Exit;
      end;
    end;
  end;
  while Peek <> EndToken do
  begin
    Statement := ParseStatementListItem;
    if Statement = nil then
      Exit;
    if not Statement.IsEmptyStatement then
      Body.Add(Statement);
  end;
end;

{ what may stand in a list: declarations as well as statements }
function TParser.ParseStatementListItem: TStatement;
begin
  case Peek of
    TToken.kFunction:
      Exit(ParseHoistableDeclaration(nil, False));
    TToken.kClass:
      begin
        Consume(TToken.kClass);
        Exit(ParseClassDeclaration(nil, False));
      end;
    TToken.kVar, TToken.kConst:
      Exit(ParseVariableStatement(TVariableDeclarationContext.kStatementListItem, nil));
    TToken.kLet:
      if IsNextLetKeyword then
        Exit(ParseVariableStatement(TVariableDeclarationContext.kStatementListItem, nil));
    TToken.kUsing:
      { a name has to follow on the same line, otherwise using is a name
        itself }
      if IsUsingAllowed and not FScanner.HasLineTerminatorAfterNext and IsAnyIdentifier(PeekAhead) then
        Exit(ParseVariableStatement(TVariableDeclarationContext.kStatementListItem, nil));
    { await using a }
    TToken.kAwait:
      if IsAwaitAllowed and IsUsingAllowed and not FScanner.HasLineTerminatorAfterNext and
        (PeekAhead = TToken.kUsing) and not FScanner.HasLineTerminatorAfterNextNext and
        IsAnyIdentifier(FScanner.PeekAheadAhead) then
        Exit(ParseVariableStatement(TVariableDeclarationContext.kStatementListItem, nil));
    TToken.kAsync:
      if (PeekAhead = TToken.kFunction) and not FScanner.HasLineTerminatorAfterNext then
      begin
        Consume(TToken.kAsync);
        Exit(ParseAsyncFunctionDeclaration(nil, False));
      end;
  else
  end;
  Result := ParseStatement(nil, nil, True);
end;

{ one statement, where no let, const or class is allowed }
function TParser.ParseStatement(Labels, OwnLabels: PAstStringList; AllowLabelledFunction: Boolean): TStatement;
var
  Block: TBlock;
  Target: TJumpTarget;
begin
  case Peek of
    TToken.kLeftBrace:
      Result := ParseBlock(Labels);
    TToken.kSemicolon:
      begin
        Next;
        Result := FNodes.EmptyStatement;
      end;
    TToken.kIf:
      Result := ParseIfStatement(Labels);
    TToken.kDo:
      Result := ParseDoWhileStatement(Labels, OwnLabels);
    TToken.kWhile:
      Result := ParseWhileStatement(Labels, OwnLabels);
    TToken.kFor:
      if IsAwaitAllowed and (PeekAhead = TToken.kAwait) then
        Result := ParseForAwaitStatement(Labels, OwnLabels)
      else
        Result := ParseForStatement(Labels, OwnLabels);
    TToken.kContinue:
      Result := ParseContinueStatement;
    TToken.kBreak:
      Result := ParseBreakStatement(Labels);
    TToken.kReturn:
      Result := ParseReturnStatement;
    TToken.kThrow:
      Result := ParseThrowStatement;
    TToken.kTry:
      begin
        if Labels = nil then
          Exit(ParseTryStatement);
        { it is made into several statements, so it needs a block that break can leave }
        Block := TBlock.Create(False, True);
        EnterTarget(Target, Block, Labels, nil, False);
        Block.Statements.Add(ParseTryStatement);
        LeaveTarget(Target);
        Result := Block;
      end;
    TToken.kWith:
      Result := ParseWithStatement(Labels);
    TToken.kSwitch:
      Result := ParseSwitchStatement(Labels);
    TToken.kFunction:
      begin
        { the message differs, as old code allows it in some places }
        if IsStrict then
          ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kStrictFunction)
        else
          ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kSloppyFunction);
        Result := nil;
      end;
    TToken.kDebugger:
      Result := ParseDebuggerStatement;
    TToken.kVar:
      Result := ParseVariableStatement(TVariableDeclarationContext.kStatement, nil);
  else
    if (Peek = TToken.kAsync) and not FScanner.HasLineTerminatorAfterNext and (PeekAhead = TToken.kFunction) then
    begin
      ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kAsyncFunctionInSingleStatementContext);
      Exit(nil);
    end;
    Result := ParseExpressionOrLabelledStatement(Labels, OwnLabels, AllowLabelledFunction);
  end;
end;

{ what is in braces, with a scope of its own }
function TParser.ParseBlock(Labels: PAstStringList; Scope: TScope): TBlock;
var
  SavedScope: TScope;
  Target: TJumpTarget;
  Statement: TStatement;
begin
  { The statements are only given to it at the end, so an error leaves it empty }
  Result := TBlock.Create(False, Labels <> nil);
  CheckStackOverflow;
  if Scope = nil then
    Scope := NewScope(TScopeType.BLOCK_SCOPE);
  SavedScope := FScope;
  FScope := Scope;
  Scope.StartPosition := PeekPosition;
  EnterTarget(Target, Result, Labels, nil, False);
  Expect(TToken.kLeftBrace);
  while Peek <> TToken.kRightBrace do
  begin
    Statement := ParseStatementListItem;
    if Statement = nil then
    begin
      LeaveTarget(Target);
      FScope := SavedScope;
      Exit;
    end;
    { a ; alone does nothing }
    if not Statement.IsEmptyStatement then
      Result.Statements.Add(Statement);
  end;
  Expect(TToken.kRightBrace);
  Scope.EndPosition := EndPosition;
  { a scope without variables is dropped }
  Result.Scope := Scope.FinalizeBlockScope;
  LeaveTarget(Target);
  FScope := SavedScope;
end;

(* if (a) function f(){}  is allowed in sloppy mode, as if there were braces *)
function TParser.ParseScopedStatement(Labels: PAstStringList): TStatement;
var
  SavedScope: TScope;
  Block: TBlock;
begin
  { nothing special in most cases }
  if IsStrict or (Peek <> TToken.kFunction) then
    Exit(ParseStatement(Labels));
  SavedScope := FScope;
  FScope := NewScope(TScopeType.BLOCK_SCOPE);
  FScope.StartPosition := Position;
  Block := TBlock.Create(False);
  Block.Statements.Add(ParseFunctionDeclaration);
  FScope.EndPosition := EndPosition;
  Block.Scope := FScope.FinalizeBlockScope;
  FScope := SavedScope;
  Result := Block;
end;

{ --- var, let, const and using --- }

{ the word and all variables behind it }
procedure TParser.ParseVariableDeclarations(Context: TVariableDeclarationContext; out Info: TDeclarationParsingResult;
  Names: PAstStringList);
var
  TargetScope: TScope;
  Within: TExpressionScope;
  FirstDeclaration, BindingsStart, Mark: LongInt;
  IsGood: Boolean;
begin
  Info.Declarations.Clear;
  Info.FirstInitializerLocation := TScriptLocation.Invalid;
  Info.BindingsLocation := TScriptLocation.Invalid;
  Info.DeclarationPosition := PeekPosition;
  TargetScope := FScope;
  case Next of
    TToken.kVar:
      begin
        Info.Mode := TVariableMode.kVar;
        TargetScope := FScope.GetDeclarationScope;
      end;
    TToken.kConst:
      Info.Mode := TVariableMode.kConst;
    TToken.kLet:
      Info.Mode := TVariableMode.kLet;
    TToken.kUsing:
      Info.Mode := TVariableMode.kUsing;
  else
    { await using }
    Consume(TToken.kUsing);
    Info.Mode := TVariableMode.kAwaitUsing;
    { it waits at the end of the block, once for all of them }
    if not TargetScope.HasAwaitUsingDeclaration then
      Inc(FFunctionState.SuspendCount);
  end;

  Within.EnterVariables(Self, Info.Mode, Names);
  FirstDeclaration := TargetScope.Declarations.Count;
  BindingsStart := PeekPosition;
  repeat
    Mark := FNames.Enter;
    IsGood := ParseVariableDeclaration(Context, Info, TargetScope, FirstDeclaration);
    FNames.Leave(Mark);
  until not IsGood or not Check(TToken.kComma);
  Within.Leave;
  Info.BindingsLocation := LocationFrom(BindingsStart);
end;

{ for messages }
function ImmutableLexicalVariableModeToString(Mode: TVariableMode): UnicodeString;
begin
  case Mode of
    TVariableMode.kUsing: Result := 'using';
    TVariableMode.kAwaitUsing: Result := 'await using';
  else
    Result := 'const';
  end;
end;

{ one of the variables, with its value }
function TParser.ParseVariableDeclaration(Context: TVariableDeclarationContext; var Info: TDeclarationParsingResult;
  TargetScope: TScope; var FirstDeclaration: LongInt): Boolean;
var
  Start: LongInt;
  Name: TAstRawString;
  Pair: TDeclarationPair;
  Location: TScriptLocation;
begin
  Result := False;
  Start := PeekPosition;
  Name := nil;
  Pair.Pattern := nil;
  if IsAnyIdentifier(Peek) then
  begin
    Name := ParseAndClassifyIdentifier(Next);
    if IsStrict and IsEvalOrArguments(Name) then
    begin
      ReportMessage(TMessageTemplate.kStrictEvalArguments);
      Exit;
    end;
    { the name is used once more, to give it its value }
    if (Peek = TToken.kAssign) or (Info.Mode = TVariableMode.kLet) or
      (Context = TVariableDeclarationContext.kForStatement) and PeekInOrOf then
      Pair.Pattern := ExpressionFromIdentifier(Name, Start)
    else
      { nothing uses it here }
      FExpressionScope.Declare(Name, Start);
  end
  else if Info.Mode in [TVariableMode.kUsing, TVariableMode.kAwaitUsing] then
  begin
    ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kDeclarationMissingInitializer, 'using');
    Exit;
  end
  else
    Pair.Pattern := ParseBindingPattern;

  Location := FScanner.Current.Location;
  Pair.Initializer := nil;
  Pair.ValuePosition := kNoSourcePosition;
  if Check(TToken.kAssign) then
  begin
    Pair.ValuePosition := PeekPosition;
    Pair.Initializer := ParseAssignmentExpressionWithIn(Context <> TVariableDeclarationContext.kForStatement);
    Location.Stop := EndPosition;
    if not Info.FirstInitializerLocation.IsValid then
      Info.FirstInitializerLocation := Location;
    { a function gets the name of its variable for messages, but not the result
      of a call }
    if (Pair.Pattern <> nil) and IsIdentifier(Pair.Pattern) then
      if Pair.Initializer.NodeType in [TNodeType.kCall, TNodeType.kCallNew] then
        FNames.RemoveLastFunction
      else
        FNames.Infer;
    SetFunctionNameFromIdentifier(Pair.Initializer, Pair.Pattern);
  end
  else if (Context <> TVariableDeclarationContext.kForStatement) or not PeekInOrOf then
  begin
    if Name = nil then
    { let [a]; has nothing to take apart }
    begin
      ReportMessageAt(LocationFrom(Start), TMessageTemplate.kDeclarationMissingInitializer, 'destructuring');
      Exit;
    end;
    if IsImmutableLexicalVariableMode(Info.Mode) then
    begin
      ReportMessageAt(LocationFrom(Start), TMessageTemplate.kDeclarationMissingInitializer,
        ImmutableLexicalVariableModeToString(Info.Mode));
      Exit;
    end;
    { let x;  is let x = undefined; }
    if Info.Mode = TVariableMode.kLet then
      Pair.Initializer := FNodes.NewUndefinedLiteral(Position);
  end;
  { they cannot be used before their value is there }
  SetInitializerPositions(TargetScope, FirstDeclaration, EndPosition);
  FirstDeclaration := TargetScope.Declarations.Count;
  Info.Declarations.Add(Pair);
  Result := True;
end;

function TParser.ParseVariableStatement(Context: TVariableDeclarationContext; Names: PAstStringList): TStatement;
var
  Info: TDeclarationParsingResult;
begin
  ParseVariableDeclarations(Context, Info, Names);
  ExpectSemicolon;
  Result := BuildInitializationBlock(Info);
end;

{ a declaration becomes assignments. Without a value nothing is to be done }
function TParser.BuildInitializationBlock(const Info: TDeclarationParsingResult): TBlock;
var
  Statements: TStatementList;
  I: LongInt;
begin
  Statements.Clear;
  for I := 0 to Info.Declarations.Count - 1 do
    if Info.Declarations[I].Initializer <> nil then
      InitializeVariables(Statements, Info.Declarations[I]);
  Result := TBlock.Create(True, Statements);
end;

procedure TParser.InitializeVariables(var Statements: TStatementList; const Pair: TDeclarationPair);
var
  Start: LongInt;
begin
  if HasError then
    Exit;
  Start := Pair.ValuePosition;
  if Start = kNoSourcePosition then
    Start := Pair.Initializer.Position;
  Statements.Add(TExpressionStatement.Create(FNodes.NewAssignment(TToken.kInit, Pair.Pattern, Pair.Initializer,
    Start), Start));
end;

{ --- functions and classes --- }

{ where only one statement is allowed, in old code }
function TParser.ParseFunctionDeclaration: TStatement;
var
  Start: LongInt;
begin
  Consume(TToken.kFunction);
  Start := Position;
  { a generator is not allowed there }
  if Check(TToken.kMul) then
  begin
    ReportMessage(TMessageTemplate.kGeneratorInSingleStatementContext);
    Exit(nil);
  end;
  Result := ParseHoistableDeclaration(Start, [], nil, False);
end;

{ function and function* }
function TParser.ParseHoistableDeclaration(Names: PAstStringList; DefaultExport: Boolean): TStatement;
var
  Start: LongInt;
begin
  Consume(TToken.kFunction);
  Start := Position;
  if Check(TToken.kMul) then
    Result := ParseHoistableDeclaration(Start, [TParseFunctionFlag.kIsGenerator], Names, DefaultExport)
  else
    Result := ParseHoistableDeclaration(Start, [], Names, DefaultExport);
end;

{ async function }
function TParser.ParseAsyncFunctionDeclaration(Names: PAstStringList; DefaultExport: Boolean): TStatement;
var
  Start: LongInt;
begin
  { the word may not be written with \u }
  if FScanner.Current.ContainsEscapes then
    ReportUnexpectedToken(TToken.kEscapedKeyword);
  Start := Position;
  Consume(TToken.kFunction);
  Result := ParseHoistableDeclaration(Start, [TParseFunctionFlag.kIsAsync], Names, DefaultExport);
end;

function TParser.ParseHoistableDeclaration(APosition: LongInt; Flags: TParseFunctionFlags; Names: PAstStringList;
  DefaultExport: Boolean): TStatement;
var
  Name, VariableName: TAstRawString;
  Validity: TFunctionNameValidity;
  Mark: LongInt;
  Func: TFunctionLiteral;
  Mode: TVariableMode;
  Kind: TVariableKind;
begin
  CheckStackOverflow;
  { async function* }
  if (TParseFunctionFlag.kIsAsync in Flags) and Check(TToken.kMul) then
    Include(Flags, TParseFunctionFlag.kIsGenerator);
  if Peek = TToken.kLeftParen then
  begin
    { only export default needs no name }
    if not DefaultExport then
    begin
      ReportMessage(TMessageTemplate.kMissingFunctionName);
      Exit(nil);
    end;
    Name := FStrings[TAstString.kDefaultString];
    VariableName := FStrings[TAstString.kDotDefaultString];
    Validity := TFunctionNameValidity.kSkipFunctionNameCheck;
  end
  else
  begin
    Validity := TFunctionNameValidity.kFunctionNameValidityUnknown;
    if IsStrictReservedWord(Peek) then
      Validity := TFunctionNameValidity.kFunctionNameIsStrictReserved;
    Name := ParseIdentifier;
    VariableName := Name;
  end;
  Mark := FNames.Enter;
  FNames.PushEnclosingName(Name);
  Func := ParseFunctionLiteral(Name, FScanner.Current.Location, Validity, FunctionKindFor(Flags), APosition,
    TFunctionSyntaxKind.kDeclaration, LanguageMode);
  { In a block it is a let. In sloppy mode it may also be a var, which is found out at the end }
  Mode := TVariableMode.kVar;
  if not FScope.IsDeclarationScope or FScope.IsModuleScope then
    Mode := TVariableMode.kLet;
  Kind := TVariableKind.NORMAL_VARIABLE;
  if not IsStrict and not FScope.IsDeclarationScope and (Flags = []) then
    Kind := TVariableKind.SLOPPY_BLOCK_FUNCTION_VARIABLE;
  Result := DeclareFunction(VariableName, Func, Mode, Kind, APosition, EndPosition, Names);
  FNames.Leave(Mark);
end;

{ the variable of the function is made here, its value when the scope is
  entered }
function TParser.DeclareFunction(Name: TAstRawString; Func: TFunctionLiteral; Mode: TVariableMode;
  Kind: TVariableKind; Start, Stop: LongInt; Names: PAstStringList): TStatement;
var
  Declaration: TFunctionDeclaration;
  WasAdded: Boolean;
  Statement: TSloppyBlockFunctionStatement;
  Init: TToken;
begin
  Declaration := TFunctionDeclaration.Create(Func, Start);
  Declare(Declaration, Name, Kind, Mode, TInitializationFlag.kCreatedInitialized, FScope, WasAdded, Start);
  if Names <> nil then
    Names.Add(Name);
  if Kind <> TVariableKind.SLOPPY_BLOCK_FUNCTION_VARIABLE then
    Exit(FNodes.EmptyStatement);
  Init := TToken.kInit;
  { in a loop the variable may have a value already }
  if FFunctionState.LoopNestingDepth > 0 then
    Init := TToken.kAssign;
  Statement := TSloppyBlockFunctionStatement.Create(Stop, Declaration.Variable, Init, FNodes.EmptyStatement);
  { if there may be a var of the function around is only known once all of it
    was read }
  FScope.GetDeclarationScope.DeclareSloppyBlockFunction(Statement);
  Result := Statement;
end;

{ class a. It is like let a = class a }
function TParser.ParseClassDeclaration(Names: PAstStringList; DefaultExport: Boolean): TStatement;
var
  Start: LongInt;
  Name, VariableName: TAstRawString;
  IsStrictReserved: Boolean;
  Within: TExpressionScope;
  Value: TExpression;
  Proxy: TVariableProxy;
begin
  Start := Position;
  IsStrictReserved := IsStrictReservedWord(Peek);
  if DefaultExport and (Peek in [TToken.kExtends, TToken.kLeftBrace]) then
  begin
    Name := FStrings[TAstString.kDefaultString];
    VariableName := FStrings[TAstString.kDotDefaultString];
  end
  else
  begin
    Name := ParseIdentifier;
    VariableName := Name;
  end;
  { a class is no pattern, whatever stands in it }
  Within.EnterExpression(Self);
  Value := ParseClassLiteral(Name, FScanner.Current.Location, IsStrictReserved, Start);
  Within.ValidateExpression;
  Within.Leave;
  Proxy := DeclareBoundVariable(VariableName, TVariableMode.kLet, Start);
  Proxy.Variable.InitializerPosition := Position;
  if Names <> nil then
    Names.Add(VariableName);
  Result := IgnoreCompletion(TExpressionStatement.Create(FNodes.NewAssignment(TToken.kInit, Proxy, Value, Start),
    kNoSourcePosition));
end;

{ --- simple statements --- }

function TParser.ParseDebuggerStatement: TStatement;
var
  Start: LongInt;
begin
  Start := PeekPosition;
  Consume(TToken.kDebugger);
  ExpectSemicolon;
  Result := TDebuggerStatement.Create(Start);
end;

{ an expression, or a label if there is a colon behind a name }
function TParser.ParseExpressionOrLabelledStatement(Labels, OwnLabels: PAstStringList;
  AllowLabelledFunction: Boolean): TStatement;
var
  Start: LongInt;
  StartsWithIdentifier: Boolean;
  Expression: TExpression;
  Name: TVariableProxy;
begin
  Start := PeekPosition;
  if Peek = TToken.kClass then
  begin
    ReportUnexpectedToken(Next);
    Exit(nil);
  end;
  { let [  is always a declaration, and those are not allowed here. The others are if they are on one line }
  if (Peek = TToken.kLet) and ((PeekAhead = TToken.kLeftBracket) or
    (PeekAhead in [TToken.kLeftBrace, TToken.kIdentifier]) and not FScanner.HasLineTerminatorAfterNext) then
  begin
    ReportMessageAt(FScanner.Following.Location, TMessageTemplate.kUnexpectedLexicalDeclaration);
    Exit(nil);
  end;
  StartsWithIdentifier := PeekAnyIdentifier;
  Expression := ParseExpression;
  if (Peek = TToken.kColon) and StartsWithIdentifier and IsIdentifier(Expression) then
  begin
    Name := TVariableProxy(Expression);
    DeclareLabel(Labels, OwnLabels, Name.Name);
    { the name was no use of a variable }
    FScope.DeleteUnresolved(Name);
    Consume(TToken.kColon);
    if (Peek = TToken.kFunction) and not IsStrict and AllowLabelledFunction then
      Exit(ParseFunctionDeclaration);
    Exit(ParseStatement(Labels, OwnLabels, AllowLabelledFunction));
  end;
  ExpectSemicolon;
  if Expression.IsFailureExpression then
    Exit(nil);
  Result := TExpressionStatement.Create(Expression, Start);
end;

{ if (condition) statement else statement }
function TParser.ParseIfStatement(Labels: PAstStringList): TStatement;
var
  Start: LongInt;
  Condition: TExpression;
  ThenStatement, ElseStatement: TStatement;
  LabelsCopy: PAstStringList;
begin
  Start := PeekPosition;
  Consume(TToken.kIf);
  Expect(TToken.kLeftParen);
  Condition := ParseExpression;
  Expect(TToken.kRightParen);
  { more labels may be added to it }
  LabelsCopy := nil;
  if Labels <> nil then
  begin
    LabelsCopy := NewStringList;
    LabelsCopy.AddAll(Labels^);
  end;
  ThenStatement := ParseScopedStatement(LabelsCopy);
  if Check(TToken.kElse) then
    ElseStatement := ParseScopedStatement(Labels)
  else
    ElseStatement := FNodes.EmptyStatement;
  Result := TIfStatement.Create(Condition, ThenStatement, ElseStatement, Start);
end;

{ continue, to the next round of a loop }
function TParser.ParseContinueStatement: TStatement;
var
  Start: LongInt;
  Name: TAstRawString;
  Target: TIterationStatement;
begin
  Start := PeekPosition;
  Consume(TToken.kContinue);
  Name := nil;
  { the label has to stand on the same line }
  if not FScanner.HasLineTerminatorBeforeNext and not IsAutoSemicolon(Peek) then
    Name := ParseIdentifier;
  Target := LookupContinueTarget(Name);
  if Target = nil then
  begin
    if Name = nil then
      ReportMessage(TMessageTemplate.kNoIterationStatement)
    else if LookupBreakTarget(Name) = nil then
      ReportMessage(TMessageTemplate.kUnknownLabel, Name.Text)
    else
      { there is one, but not of a loop }
      ReportMessage(TMessageTemplate.kIllegalContinue, Name.Text);
    Exit(nil);
  end;
  ExpectSemicolon;
  Result := TContinueStatement.Create(Target, Start);
end;

{ break, out of a loop, a switch or a block with a label }
function TParser.ParseBreakStatement(Labels: PAstStringList): TStatement;
var
  Start: LongInt;
  Name: TAstRawString;
  Target: TBreakableStatement;
begin
  Start := PeekPosition;
  Consume(TToken.kBreak);
  Name := nil;
  if not FScanner.HasLineTerminatorBeforeNext and not IsAutoSemicolon(Peek) then
    Name := ParseIdentifier;
  { a: break a;  does nothing }
  if (Name <> nil) and ContainsLabel(Labels, Name) then
  begin
    ExpectSemicolon;
    Exit(FNodes.EmptyStatement);
  end;
  Target := LookupBreakTarget(Name);
  if Target = nil then
  begin
    if Name = nil then
      ReportMessage(TMessageTemplate.kIllegalBreak)
    else
      ReportMessage(TMessageTemplate.kUnknownLabel, Name.Text);
    Exit(nil);
  end;
  ExpectSemicolon;
  Result := TBreakStatement.Create(Target, Start);
end;

{ return }
function TParser.ParseReturnStatement: TStatement;
var
  Location: TScriptLocation;
  Value: TExpression;
begin
  Consume(TToken.kReturn);
  Location := FScanner.Current.Location;
  case FScope.GetDeclarationScope.ScopeType of
    { there is no function around }
    TScopeType.SCRIPT_SCOPE, TScopeType.REPL_MODE_SCOPE, TScopeType.EVAL_SCOPE, TScopeType.MODULE_SCOPE:
      begin
        ReportMessageAt(Location, TMessageTemplate.kIllegalReturn);
        Exit(nil);
      end;
    TScopeType.BLOCK_SCOPE:
      { nor in the static block of a class }
      if IsClassStaticInitializerFunction(FFunctionState.Kind) then
      begin
        ReportMessageAt(Location, TMessageTemplate.kIllegalReturn);
        Exit(nil);
      end;
  else
  end;
  Value := nil;
  if not FScanner.HasLineTerminatorBeforeNext and not IsAutoSemicolon(Peek) then
    Value := ParseExpression;
  ExpectSemicolon;
  Result := BuildReturnStatement(Value, Location.Start, EndPosition);
end;

{ with (object) statement. In strict code there is none }
function TParser.ParseWithStatement(Labels: PAstStringList): TStatement;
var
  Start: LongInt;
  Expression: TExpression;
  WithScope, SavedScope: TScope;
  Body: TStatement;
begin
  Consume(TToken.kWith);
  Start := Position;
  if IsStrict then
  begin
    ReportMessage(TMessageTemplate.kStrictWith);
    Exit(nil);
  end;
  Expect(TToken.kLeftParen);
  Expression := ParseExpression;
  Expect(TToken.kRightParen);
  { any name in it may mean a member of the object }
  WithScope := NewScope(TScopeType.WITH_SCOPE);
  SavedScope := FScope;
  FScope := WithScope;
  WithScope.StartPosition := Position;
  Body := ParseStatement(Labels);
  WithScope.EndPosition := EndPosition;
  FScope := SavedScope;
  Result := TWithStatement.Create(WithScope, Expression, Body, Start);
end;

{ throw value }
function TParser.ParseThrowStatement: TStatement;
var
  Start: LongInt;
  Value: TExpression;
begin
  Consume(TToken.kThrow);
  Start := Position;
  { without this rule the ; would come right behind throw }
  if FScanner.HasLineTerminatorBeforeNext then
  begin
    ReportMessage(TMessageTemplate.kNewlineAfterThrow);
    Exit(nil);
  end;
  Value := ParseExpression;
  ExpectSemicolon;
  Result := TExpressionStatement.Create(TThrow.Create(Value, Start), Start);
end;

{ --- switch --- }

{ case value: or default:, and the statements behind it }
function TParser.ParseCaseClause(var DefaultSeen: Boolean): TCaseClause;
var
  CaseLabel: TExpression;
  Statements: TStatementList;
  Statement: TStatement;
begin
  CaseLabel := nil;
  if Check(TToken.kCase) then
    CaseLabel := ParseExpression
  else
  begin
    Expect(TToken.kDefault);
    { only one is allowed }
    if DefaultSeen then
    begin
      ReportMessage(TMessageTemplate.kMultipleDefaultsInSwitch);
      Exit(nil);
    end;
    DefaultSeen := True;
  end;
  Expect(TToken.kColon);
  Statements.Clear;
  while not (Peek in [TToken.kCase, TToken.kDefault, TToken.kRightBrace]) do
  begin
    Statement := ParseStatementListItem;
    if Statement = nil then
      Exit(nil);
    if not Statement.IsEmptyStatement then
      Statements.Add(Statement);
  end;
  Result := TCaseClause.Create(CaseLabel, Statements);
end;

{ switch (value) with all its cases }
function TParser.ParseSwitchStatement(Labels: PAstStringList): TStatement;
var
  Start, I: LongInt;
  Tag: TExpression;
  Switch: TSwitchStatement;
  SavedScope, SwitchScope: TScope;
  Target: TJumpTarget;
  DefaultSeen: Boolean;
  Clause: TCaseClause;
begin
  Start := PeekPosition;
  Consume(TToken.kSwitch);
  Expect(TToken.kLeftParen);
  Tag := ParseExpression;
  Expect(TToken.kRightParen);
  Switch := TSwitchStatement.Create(Tag, Start);
  SavedScope := FScope;
  FScope := NewScope(TScopeType.BLOCK_SCOPE);
  FScope.StartPosition := Start;
  { the order of the text is not the one in which it is run }
  FScope.IsNonlinear := True;
  EnterTarget(Target, Switch, Labels, nil, True);
  DefaultSeen := False;
  Expect(TToken.kLeftBrace);
  Clause := nil;
  while Peek <> TToken.kRightBrace do
  begin
    Clause := ParseCaseClause(DefaultSeen);
    if Clause = nil then
      Break;
    Switch.Cases.Add(Clause);
  end;
  Result := nil;
  if (Clause <> nil) or not HasError then
  begin
    Expect(TToken.kRightBrace);
    FScope.EndPosition := EndPosition;
    SwitchScope := FScope.FinalizeBlockScope;
    Result := Switch;
    if SwitchScope <> nil then
    begin
      { a case may have been jumped over, so it is never certain that they have their values }
      for I := 0 to SwitchScope.Locals.Count - 1 do
        SwitchScope.Locals[I].InitializerPosition := High(LongInt);
      Result := RewriteSwitchStatement(Switch, SwitchScope);
    end;
  end;
  LeaveTarget(Target);
  FScope := SavedScope;
end;

(* What is asked for may not see the variables of the cases:
    { .tag = x; { switch (.tag) ... } }  *)
function TParser.RewriteSwitchStatement(Switch: TSwitchStatement; Scope: TScope): TStatement;
var
  Block, CasesBlock: TBlock;
  TagVariable: TVariable;
begin
  { the value goes into a variable first }
  Block := TBlock.Create(False);
  TagVariable := NewTemporary(TAstString.kDotSwitchTagString);
  Block.Statements.Add(IgnoreCompletion(TExpressionStatement.Create(FNodes.NewAssignment(TToken.kAssign,
    TVariableProxy.Create(TagVariable), Switch.Tag, Switch.Tag.Position), kNoSourcePosition)));
  Switch.Tag := TVariableProxy.Create(TagVariable);
  CasesBlock := TBlock.Create(False);
  CasesBlock.Statements.Add(Switch);
  CasesBlock.Scope := Scope;
  Block.Statements.Add(CasesBlock);
  Result := Block;
end;

{ --- try --- }

{ try, catch and finally }
function TParser.ParseTryStatement: TStatement;
var
  Start: LongInt;
  Snapshot: TScopeSnapshot;
  HasSnapshot: Boolean;
  TryBlock, CatchBlock, FinallyBlock: TBlock;
  Info: TCatchInfo;
  Inner: TTryCatchStatement;
begin
  Consume(TToken.kTry);
  Start := Position;
  { a generator may keep variables in registers if they are not used in a try }
  HasSnapshot := FHasGeneratorInScopeChain;
  if HasSnapshot then
    Snapshot.Start(FScope);
  TryBlock := ParseBlock(nil);
  if HasSnapshot then
  begin
    Snapshot.MarkUnresolvedVariablesAsInsideTryCatch;
    Snapshot.Finish;
  end;
  { one of the two is needed }
  if not (Peek in [TToken.kCatch, TToken.kFinally]) then
  begin
    ReportMessage(TMessageTemplate.kNoCatchOrFinally);
    Exit(nil);
  end;
  Info.Pattern := nil;
  Info.Variable := nil;
  Info.Scope := nil;
  CatchBlock := nil;
  FinallyBlock := nil;
  if Check(TToken.kCatch) then
    if Check(TToken.kLeftParen) then
    begin
      if not ParseCatchWithBinding(Info, CatchBlock) then
        Exit(nil);
    end
    else
      CatchBlock := ParseBlock(nil);
  if Check(TToken.kFinally) then
    FinallyBlock := ParseBlock(nil);
  if HasError then
    Exit(nil);
  if (CatchBlock <> nil) and (FinallyBlock <> nil) then
  begin
    (* try { try ... catch ... } finally ... *)
    Inner := TTryCatchStatement.Create(TryBlock, Info.Scope, CatchBlock, TCatchPrediction.CAUGHT, kNoSourcePosition);
    TryBlock := TBlock.Create(False);
    TryBlock.Statements.Add(Inner);
    CatchBlock := nil;
  end;
  if CatchBlock <> nil then
    Result := TTryCatchStatement.Create(TryBlock, Info.Scope, CatchBlock, TCatchPrediction.CAUGHT, Start)
  else
    Result := TTryFinallyStatement.Create(TryBlock, FinallyBlock, Start);
end;

{ There are three scopes. The outermost has only the exception, the next what a pattern takes out of it, and the
  innermost is the one of the block }
function TParser.ParseCatchWithBinding(var Info: TCatchInfo; out Block: TBlock): Boolean;
var
  SavedScope: TScope;
begin
  SavedScope := FScope;
  Info.Scope := NewScope(TScopeType.CATCH_SCOPE);
  Info.Scope.StartPosition := Position;
  FScope := Info.Scope;
  FScope := NewScope(TScopeType.BLOCK_SCOPE);
  Result := ParseCatchBinding(Info, Block);
  FScope := SavedScope;
  Info.Scope.EndPosition := EndPosition;
end;

{ what is in the brackets, and then the block }
function TParser.ParseCatchBinding(var Info: TCatchInfo; out Block: TBlock): Boolean;
var
  Name, Conflict: TAstRawString;
  FirstDeclaration: LongInt;
  Within: TExpressionScope;
  Pair: TDeclarationPair;
  Statements, Initializers: TStatementList;
  InnerBlock: TBlock;
begin
  Result := False;
  Block := nil;
  Statements.Clear;
  FScope.StartPosition := PeekPosition;
  if PeekAnyIdentifier then
  begin
    Name := ParseNonRestrictedIdentifier;
    if HasError then
      Exit;
    Info.Variable := Info.Scope.DeclareCatchVariableName(Name);
  end
  else
  begin
    { a pattern needs a variable that holds the exception }
    Info.Variable := Info.Scope.DeclareCatchVariableName(FStrings[TAstString.kDotCatchString]);
    FirstDeclaration := FScope.Declarations.Count;
    Within.EnterVariables(Self, TVariableMode.kLet, nil);
    Info.Pattern := ParseBindingPattern;
    SetInitializerPositions(FScope, FirstDeclaration, EndPosition);
    Within.Leave;
    if HasError then
      Exit;
    { let pattern = exception, before the block }
    Pair.Pattern := Info.Pattern;
    Pair.Initializer := TVariableProxy.Create(Info.Variable);
    Pair.ValuePosition := kNoSourcePosition;
    Initializers.Clear;
    InitializeVariables(Initializers, Pair);
    Statements.Add(TBlock.Create(True, Initializers));
  end;
  Expect(TToken.kRightParen);
  InnerBlock := ParseBlock(nil);
  Statements.Add(InnerBlock);
  if InnerBlock.Scope <> nil then
  begin
    (* catch (e) { let e; } *)
    Conflict := nil;
    if Info.Pattern <> nil then
      Conflict := InnerBlock.Scope.FindVariableDeclaredIn(FScope, TVariableMode.kVar)
    else if InnerBlock.Scope.LookupLocal(Info.Variable.Name) <> nil then
      Conflict := Info.Variable.Name;
    if Conflict <> nil then
      ReportVarRedeclarationIn(Conflict, InnerBlock.Scope);
  end;
  FScope.EndPosition := EndPosition;
  Block := TBlock.Create(False, Statements);
  Block.Scope := FScope.FinalizeBlockScope;
  Result := True;
end;
