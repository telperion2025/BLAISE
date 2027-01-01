{ v8.call_printer - finds the call or the value in a syntax tree that an error is about, and writes it as text for the
  message, as in "a.b is not a function". After Chromium 150's CallPrinter in v8/src/ast/prettyprinter.*. Copyright 2012
  the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.call_printer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.globals;

type
  { what else the value was needed for }
  TErrorHint = (kNone, kNormalIterator, kAsyncIterator, kCallAndNormalIterator, kCallAndAsyncIterator);

  { goes through the function as a printer does, but only writes from the place of the error on }
  TCallPrinter = class
  private
    FText: UnicodeString;
    FPosition, FPrintCount: LongInt;
    { IsFound: it is within the part to be written. IsDone: that part is over }
    FIsFound, FIsDone, FIsIteratorError, FIsAsyncIteratorError, FIsCallError, FIsAboutSpread: Boolean;
    FSpreadArgument: TExpression;
    FDestructuringProperty: TObjectLiteralProperty;
    FDestructuringAssignment: TAssignment;
    FFunctionKind: TFunctionKind;
    function ShouldPrint: Boolean; inline;
    procedure Print(const S: UnicodeString);
    procedure PrintLiteral(Node: TLiteral; IsQuoted: Boolean);
    procedure Find(Node: TAstNode; WantsText: Boolean = False);
    procedure FindStatements(const List: TStatementList);
    procedure FindArguments(const List: TExpressionList);
    procedure VisitForOf(Node: TForOfStatement);
    procedure VisitArrayLiteral(Node: TArrayLiteral);
    procedure VisitAssignment(Node: TAssignment);
    procedure VisitYieldStar(Node: TSuspend);
    procedure VisitProperty(Node: TProperty);
    procedure VisitCall(Node: TCallBase);
    procedure VisitOperation(Left, Right: TExpression; const Op: UnicodeString);
    procedure VisitNary(Node: TNaryOperation);
    procedure VisitImportCall(Node: TImportCallExpression);
    procedure VisitClass(Node: TClassLiteral);
    procedure VisitStaticElements(Node: TInitializeClassStaticElementsStatement);
    procedure VisitExpression(Node: TExpression);
    procedure VisitStatement(Node: TAstNode);
    procedure Visit(Node: TAstNode);
  public
    { AIsAboutSpread: what is after ... in a call is wrong, not the function }
    constructor Create(AIsAboutSpread: Boolean);
    { '' if there is nothing at this place }
    function PrintAt(Literal: TFunctionLiteral; Position: LongInt): UnicodeString;
    function Hint: TErrorHint;
    property SpreadArgument: TExpression read FSpreadArgument;
    property DestructuringProperty: TObjectLiteralProperty read FDestructuringProperty;
    property DestructuringAssignment: TAssignment read FDestructuringAssignment;
  end;

implementation

uses
  v8.ast_value_factory, v8.heap, v8.isolate, v8.object_, v8.objects, v8.regexp_flags, v8.roots, v8.string_, v8.token;

constructor TCallPrinter.Create(AIsAboutSpread: Boolean);
begin
  inherited Create;
  FIsAboutSpread := AIsAboutSpread;
end;

{ without a hint the message is just that it is no function }
function TCallPrinter.Hint: TErrorHint;
begin
  Result := TErrorHint.kNone;
  if FIsCallError then
  begin
    if FIsIteratorError then
      Result := TErrorHint.kCallAndNormalIterator
    else if FIsAsyncIteratorError then
      Result := TErrorHint.kCallAndAsyncIterator;
  end
  else if FIsIteratorError then
    Result := TErrorHint.kNormalIterator
  else if FIsAsyncIteratorError then
    Result := TErrorHint.kAsyncIterator;
end;

{ all of the function is visited again, as the position is all that is known }
function TCallPrinter.PrintAt(Literal: TFunctionLiteral; Position: LongInt): UnicodeString;
begin
  FPrintCount := 0;
  FPosition := Position;
  Find(Literal);
  Result := FText;
end;

{ before the place nothing is written, and everything is looked into }
procedure TCallPrinter.Find(Node: TAstNode; WantsText: Boolean);
var
  Count: LongInt;
begin
  { a function that is too deep is only left without its text }
  if (Node = nil) or IsStackLow then
    Exit;
  if not FIsFound then
    Visit(Node)
  else
  begin
    if WantsText then
    begin
      Count := FPrintCount;
      { something may have no text of its own }
      Visit(Node);
      if FPrintCount <> Count then
        Exit;
    end;
    Print('(intermediate value)');
  end;
end;

{ between the two }
function TCallPrinter.ShouldPrint: Boolean;
begin
  Result := FIsFound and not FIsDone;
end;

procedure TCallPrinter.Print(const S: UnicodeString);
begin
  if not ShouldPrint then
    Exit;
  Inc(FPrintCount);
  FText := FText + S;
end;

procedure TCallPrinter.PrintLiteral(Node: TLiteral; IsQuoted: Boolean);
var
  S: UnicodeString;
begin
  S := '';
  case Node.LiteralType of
    TLiteralType.kSmi:
      S := ToUnicodeString(NumberToString(NewNumberFromInt(Node.SmiValue)));
    { as the script would see it }
    TLiteralType.kHeapNumber:
      S := ToUnicodeString(NumberToString(NewNumber(Node.AsNumber)));
    TLiteralType.kString:
      S := Node.AsRawString.Text;
    TLiteralType.kConsString:
      S := Node.AsConsString.Text;
    TLiteralType.kBoolean:
      if Node.BooleanValue then
        S := 'true'
      else
        S := 'false';
    TLiteralType.kUndefined:
      S := 'undefined';
    TLiteralType.kNull:
      S := 'null';
    TLiteralType.kBigInt:
      { V8 has forgotten these }
      Exit;
  end;
  { the text stands in quotation marks, a name not }
  if IsQuoted and (Node.LiteralType in [TLiteralType.kString, TLiteralType.kConsString]) then
    S := '"' + S + '"';
  Print(S);
end;

procedure TCallPrinter.FindStatements(const List: TStatementList);
var
  I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    Find(List[I]);
end;

procedure TCallPrinter.FindArguments(const List: TExpressionList);
var
  I: LongInt;
begin
  { of a call that is found only the function is shown }
  if FIsFound then
    Exit;
  for I := 0 to List.Count - 1 do
    Find(List[I]);
end;

procedure TCallPrinter.VisitForOf(Node: TForOfStatement);
var
  IsHere: Boolean;
begin
  Find(Node.Each);
  { there may have been no iterator }
  IsHere := False;
  if Node.Subject.Position = FPosition then
  begin
    FIsAsyncIteratorError := Node.IsAsync;
    FIsIteratorError := not FIsAsyncIteratorError;
    IsHere := not FIsFound;
    if IsHere then
      FIsFound := True;
  end;
  Find(Node.Subject, True);
  if IsHere then
  begin
    FIsDone := True;
    FIsFound := False;
  end;
  Find(Node.Body);
end;

procedure TCallPrinter.VisitArrayLiteral(Node: TArrayLiteral);
var
  I: LongInt;
  Each: TExpression;
begin
  Print('[');
  for I := 0 to Node.Values.Count - 1 do
  begin
    if I <> 0 then
      Print(',');
    { [...a], where a cannot be gone through }
    Each := Node.Values[I];
    if Each.IsSpread and not FIsFound and (TSpread(Each).Expression.Position = FPosition) then
    begin
      FIsFound := True;
      FIsIteratorError := True;
      Find(TSpread(Each).Expression, True);
      FIsDone := True;
      Exit;
    end;
    Find(Each, True);
  end;
  Print(']');
end;

procedure TCallPrinter.VisitAssignment(Node: TAssignment);
var
  IsHere: Boolean;
  Target: TObjectLiteral;
  I: LongInt;
begin
  IsHere := False;
  if Node.Target.NodeType = TNodeType.kObjectLiteral then
  begin
    { of undefined or null nothing can be taken by a pattern }
    Target := TObjectLiteral(Node.Target);
    if Target.Position = FPosition then
    begin
      IsHere := not FIsFound;
      FIsFound := True;
      FDestructuringAssignment := Node;
    end
    else
      for I := 0 to Target.Properties.Count - 1 do
        { the pattern of this property is the one that failed }
        if Target.Properties[I].Value.Position = FPosition then
        begin
          IsHere := not FIsFound;
          FIsFound := True;
          FDestructuringProperty := Target.Properties[I];
          FDestructuringAssignment := Node;
          Break;
        end;
  end;
  if IsHere then
    Find(Node.Value, True)
  else
  begin
    if FIsFound then
    begin
      Find(Node.Target, True);
      Exit;
    end;
    Find(Node.Target);
    { [a] = b, where b cannot be gone through }
    if Node.Target.NodeType = TNodeType.kArrayLiteral then
    begin
      if Node.Value.Position = FPosition then
      begin
        FIsIteratorError := True;
        IsHere := not FIsFound;
        FIsFound := True;
      end;
      Find(Node.Value, True);
    end
    else
      Find(Node.Value);
  end;
  { what comes from here on belongs to something else }
  if IsHere then
  begin
    FIsDone := True;
    FIsFound := False;
  end;
end;

procedure TCallPrinter.VisitYieldStar(Node: TSuspend);
begin
  if not FIsFound and (Node.Expression.Position = FPosition) then
  begin
    FIsFound := True;
    if IsAsyncFunction(FFunctionKind) then
      FIsAsyncIteratorError := True
    else
      FIsIteratorError := True;
    Print('yield* ');
  end;
  Find(Node.Expression);
end;

procedure TCallPrinter.VisitProperty(Node: TProperty);
begin
  Find(Node.Obj, True);
  { a.b is written so, others with brackets }
  if Node.Key.IsLiteral and (TLiteral(Node.Key).LiteralType = TLiteralType.kString) then
  begin
    if Node.IsOptionalChainLink then
      Print('?');
    Print('.');
    PrintLiteral(TLiteral(Node.Key), False);
    Exit;
  end;
  if Node.IsOptionalChainLink then
    Print('?.');
  Print('[');
  Find(Node.Key, True);
  Print(']');
end;

procedure TCallPrinter.VisitCall(Node: TCallBase);
var
  IsHere, IsNew: Boolean;
begin
  IsNew := Node.NodeType = TNodeType.kCallNew;
  IsHere := False;
  { the call itself failed }
  if Node.Position = FPosition then
  begin
    { the last argument is what cannot be gone through }
    if FIsAboutSpread and (Node.Arguments.Count > 0) and Node.Arguments[Node.Arguments.Count - 1].IsSpread then
    begin
      FIsFound := True;
      FSpreadArgument := TSpread(Node.Arguments[Node.Arguments.Count - 1]).Expression;
      Find(FSpreadArgument, True);
      FIsDone := True;
      FIsFound := False;
      Exit;
    end;
    FIsCallError := True;
    IsHere := not FIsFound;
  end;
  if IsHere then
    FIsFound := True;
  if IsNew then
    Find(Node.Expression, IsHere or FIsIteratorError)
  else
  begin
    Find(Node.Expression, True);
    { the call is part of what is shown, but its arguments could be long }
    if not IsHere and not FIsIteratorError then
      Print('(...)');
  end;
  FindArguments(Node.Arguments);
  if IsHere then
  begin
    FIsDone := True;
    FIsFound := False;
  end;
end;

procedure TCallPrinter.VisitOperation(Left, Right: TExpression; const Op: UnicodeString);
begin
  Print('(');
  Find(Left, True);
  Print(' ');
  Print(Op);
  Print(' ');
  Find(Right, True);
  Print(')');
end;

procedure TCallPrinter.VisitNary(Node: TNaryOperation);
var
  I: LongInt;
begin
  Print('(');
  Find(Node.First, True);
  for I := 0 to Node.Subsequent.Count - 1 do
  begin
    Print(' ');
    Print(UnicodeString(kTokenStrings[Node.Op]));
    Print(' ');
    Find(Node.Subsequent[I].Expression, True);
  end;
  Print(')');
end;

procedure TCallPrinter.VisitImportCall(Node: TImportCallExpression);
begin
  Print('import');
  if Node.Phase = TModuleImportPhase.kSource then
    Print('.source')
  else if Node.Phase = TModuleImportPhase.kDefer then
    Print('.defer');
  Print('(');
  Find(Node.Specifier, True);
  if Node.ImportOptions <> nil then
  begin
    Print(', ');
    Find(Node.ImportOptions, True);
  end;
  Print(')');
end;

{ only what can have an error in it is looked at }
procedure TCallPrinter.VisitClass(Node: TClassLiteral);
var
  I: LongInt;
begin
  Find(Node.Extends);
  for I := 0 to Node.PublicMembers.Count - 1 do
    Find(Node.PublicMembers[I].Value);
  for I := 0 to Node.PrivateMembers.Count - 1 do
    Find(Node.PrivateMembers[I].Value);
end;

procedure TCallPrinter.VisitStaticElements(Node: TInitializeClassStaticElementsStatement);
var
  I: LongInt;
begin
  for I := 0 to Node.Elements.Count - 1 do
    if Node.Elements[I].ClassProperty <> nil then
      Find(Node.Elements[I].ClassProperty.Value)
    else
      Find(Node.Elements[I].StaticBlock);
end;

procedure TCallPrinter.VisitExpression(Node: TExpression);
var
  I: LongInt;
  Flag: TRegExpFlag;
  OldKind: TFunctionKind;
begin
  case Node.NodeType of
    TNodeType.kFunctionLiteral:
      begin
        { await and yield* in it depend on what kind of function it is }
        OldKind := FFunctionKind;
        FFunctionKind := TFunctionLiteral(Node).Kind;
        FindStatements(TFunctionLiteral(Node).Body);
        FFunctionKind := OldKind;
      end;
    TNodeType.kClassLiteral:
      VisitClass(TClassLiteral(Node));
    TNodeType.kConditionalChain:
      begin
        for I := 0 to TConditionalChain(Node).Entries.Count - 1 do
        begin
          Find(TConditionalChain(Node).Entries[I].Condition);
          Find(TConditionalChain(Node).Entries[I].ThenExpression);
        end;
        Find(TConditionalChain(Node).ElseExpression);
      end;
    TNodeType.kConditional:
      begin
        Find(TConditional(Node).Condition);
        Find(TConditional(Node).ThenExpression);
        Find(TConditional(Node).ElseExpression);
      end;
    TNodeType.kLiteral:
      PrintLiteral(TLiteral(Node), True);
    TNodeType.kRegExpLiteral:
      begin
        Print('/' + TRegExpLiteral(Node).Pattern.Text + '/');
        for Flag := Low(TRegExpFlag) to High(TRegExpFlag) do
          if Flag in TRegExpLiteral(Node).Flags then
            Print(UnicodeString(kRegExpFlagLetters[Flag]));
      end;
    TNodeType.kObjectLiteral:
      begin
        { an object is shown empty but for its values }
        Print('{');
        for I := 0 to TObjectLiteral(Node).Properties.Count - 1 do
          Find(TObjectLiteral(Node).Properties[I].Value);
        Print('}');
      end;
    TNodeType.kArrayLiteral:
      VisitArrayLiteral(TArrayLiteral(Node));
    TNodeType.kVariableProxy:
      Print(TVariableProxy(Node).Name.Text);
    TNodeType.kAssignment, TNodeType.kCompoundAssignment:
      VisitAssignment(TAssignment(Node));
    TNodeType.kYield, TNodeType.kAwait:
      Find(TSuspend(Node).Expression);
    TNodeType.kYieldStar:
      VisitYieldStar(TSuspend(Node));
    TNodeType.kThrow:
      Find(TThrow(Node).Exception);
    TNodeType.kOptionalChain:
      Find(TOptionalChain(Node).Expression);
    TNodeType.kProperty:
      VisitProperty(TProperty(Node));
    TNodeType.kCall, TNodeType.kCallNew:
      VisitCall(TCallBase(Node));
    TNodeType.kCallRuntime:
      FindArguments(TCallRuntime(Node).Arguments);
    TNodeType.kSuperCallForwardArgs:
      begin
        Find(TSuperCallForwardArgs(Node).Expression, True);
        Print('(...forwarded args...)');
      end;
    TNodeType.kUnaryOperation:
      begin
        Print('(' + UnicodeString(kTokenStrings[TUnaryOperation(Node).Op]));
        { these are words and need a space }
        if TUnaryOperation(Node).Op in [TToken.kDelete, TToken.kTypeOf, TToken.kVoid] then
          Print(' ');
        Find(TUnaryOperation(Node).Expression, True);
        Print(')');
      end;
    TNodeType.kCountOperation:
      begin
        Print('(');
        if TCountOperation(Node).IsPrefix then
          Print(UnicodeString(kTokenStrings[TCountOperation(Node).Op]));
        Find(TCountOperation(Node).Expression, True);
        if not TCountOperation(Node).IsPrefix then
          Print(UnicodeString(kTokenStrings[TCountOperation(Node).Op]));
        Print(')');
      end;
    TNodeType.kBinaryOperation:
      VisitOperation(TBinaryOperation(Node).Left, TBinaryOperation(Node).Right,
        UnicodeString(kTokenStrings[TBinaryOperation(Node).Op]));
    TNodeType.kCompareOperation:
      VisitOperation(TCompareOperation(Node).Left, TCompareOperation(Node).Right,
        UnicodeString(kTokenStrings[TCompareOperation(Node).Op]));
    TNodeType.kNaryOperation:
      VisitNary(TNaryOperation(Node));
    TNodeType.kSpread:
      begin
        Print('(...');
        Find(TSpread(Node).Expression, True);
        Print(')');
      end;
    TNodeType.kTemplateLiteral:
      { only the values, not the texts }
      for I := 0 to TTemplateLiteral(Node).Substitutions.Count - 1 do
        Find(TTemplateLiteral(Node).Substitutions[I], True);
    TNodeType.kImportCallExpression:
      VisitImportCall(TImportCallExpression(Node));
    TNodeType.kThisExpression:
      Print('this');
    TNodeType.kSuperCallReference:
      Print('super');
  end;
end;

procedure TCallPrinter.VisitStatement(Node: TAstNode);
var
  I: LongInt;
begin
  case Node.NodeType of
    TNodeType.kBlock:
      FindStatements(TBlock(Node).Statements);
    TNodeType.kExpressionStatement:
      Find(TExpressionStatement(Node).Expression);
    TNodeType.kSloppyBlockFunctionStatement:
      Find(TSloppyBlockFunctionStatement(Node).Statement);
    TNodeType.kIfStatement:
      begin
        Find(TIfStatement(Node).Condition);
        Find(TIfStatement(Node).ThenStatement);
        Find(TIfStatement(Node).ElseStatement);
      end;
    TNodeType.kReturnStatement:
      Find(TReturnStatement(Node).Expression);
    TNodeType.kWithStatement:
      begin
        Find(TWithStatement(Node).Expression);
        Find(TWithStatement(Node).Statement);
      end;
    TNodeType.kSwitchStatement:
      begin
        Find(TSwitchStatement(Node).Tag);
        for I := 0 to TSwitchStatement(Node).Cases.Count - 1 do
        begin
          Find(TSwitchStatement(Node).Cases[I].CaseLabel);
          FindStatements(TSwitchStatement(Node).Cases[I].Statements);
        end;
      end;
    TNodeType.kDoWhileStatement:
      begin
        Find(TDoWhileStatement(Node).Body);
        Find(TDoWhileStatement(Node).Condition);
      end;
    TNodeType.kWhileStatement:
      begin
        Find(TWhileStatement(Node).Condition);
        Find(TWhileStatement(Node).Body);
      end;
    TNodeType.kForStatement:
      begin
        Find(TForStatement(Node).Init);
        Find(TForStatement(Node).Condition);
        Find(TForStatement(Node).Next);
        Find(TForStatement(Node).Body);
      end;
    TNodeType.kForInStatement:
      begin
        Find(TForInStatement(Node).Each);
        Find(TForInStatement(Node).Subject);
        Find(TForInStatement(Node).Body);
      end;
    TNodeType.kForOfStatement:
      VisitForOf(TForOfStatement(Node));
    TNodeType.kTryCatchStatement:
      begin
        Find(TTryCatchStatement(Node).TryBlock);
        Find(TTryCatchStatement(Node).CatchBlock);
      end;
    TNodeType.kTryFinallyStatement:
      begin
        Find(TTryFinallyStatement(Node).TryBlock);
        Find(TTryFinallyStatement(Node).FinallyBlock);
      end;
    TNodeType.kInitializeClassMembersStatement:
      for I := 0 to TInitializeClassMembersStatement(Node).Fields.Count - 1 do
        Find(TInitializeClassMembersStatement(Node).Fields[I].Value);
    TNodeType.kInitializeClassStaticElementsStatement:
      VisitStaticElements(TInitializeClassStaticElementsStatement(Node));
  end;
end;

{ a declaration is neither, and has nothing to show }
procedure TCallPrinter.Visit(Node: TAstNode);
begin
  if Node is TExpression then
    VisitExpression(TExpression(Node))
  else
    VisitStatement(Node);
end;

end.
