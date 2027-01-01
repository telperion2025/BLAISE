{ v8.prettyprinter - Writes the syntax tree of a function and its scopes as text, to look at and to compare with what V8
  writes with --print-ast and --print-scopes.
  After Chromium 150's v8/src/ast/prettyprinter.* and the printing part of scopes.cc. Copyright 2012 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. The part
  that writes the call that failed into an error message is v8.call_printer. }
unit v8.prettyprinter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$minfpconstprec 64}{$scopedenums on}

interface

uses
  v8.ast, v8.ast_value_factory;

type
  { for each node its name, and what is in it with a dot more in front of it }
  TAstPrinter = class
  private
    { longer than what is there, so that it need not grow each time }
    FText: UnicodeString;
    FLength, FIndent: LongInt;
    procedure Print(const S: UnicodeString); overload;
    procedure Print(const S: UnicodeString; Number: LongInt); overload;
    procedure PrintIndented(const S: UnicodeString);
    { a node: what is up to Leave belongs to it }
    procedure Enter(const S: UnicodeString; Position: LongInt); overload;
    procedure Enter(const S: UnicodeString); overload;
    procedure Leave;
    procedure PrintLiteral(Literal: TLiteral; Quote: Boolean);
    procedure PrintLiteralIndented(const Info: UnicodeString; Literal: TLiteral; Quote: Boolean); overload;
    procedure PrintLiteralIndented(const Info, Value: UnicodeString; Quote: Boolean); overload;
    procedure PrintVariable(const Info: UnicodeString; Variable: TVariable; Name: TAstRawString);
    procedure PrintNamed(const Name: UnicodeString; Node: TAstNode);
    procedure PrintStatements(const Statements: TStatementList);
    procedure PrintExpressions(const Expressions: TExpressionList);
    procedure PrintObjectProperty(Each: TObjectLiteralProperty);
    procedure PrintClassProperty(Each: TClassLiteralProperty);
    procedure PrintClassProperties(const List: TClassPropertyList);
    procedure VisitStatement(Node: TStatement);
    procedure VisitExpression(Node: TExpression);
    procedure VisitTryCatch(Node: TTryCatchStatement);
    procedure VisitClassLiteral(Node: TClassLiteral);
    procedure VisitConditionalChain(Node: TConditionalChain);
    procedure VisitVariableProxy(Node: TVariableProxy);
    procedure VisitProperty(Node: TProperty);
    procedure VisitTemplateLiteral(Node: TTemplateLiteral);
    procedure Visit(Node: TAstNode);
    procedure Spaces(Count: LongInt; const S: UnicodeString);
    procedure PrintName(Variable: TVariable);
    procedure PrintVar(Indent: LongInt; Variable: TVariable);
    procedure PrintMap(Indent: LongInt; const Caption: UnicodeString; const Map: TVariableMap; Dynamic: Boolean;
      FunctionVariable: TVariable);
    procedure PrintDeclarationScope(Indent: LongInt; Scope: TDeclarationScope);
    procedure PrintClassScope(Indent: LongInt; Scope: TClassScope);
    procedure PrintOneScope(Scope: TScope; Indent: LongInt);
  public
    function PrintProgram(Literal: TFunctionLiteral): UnicodeString;
    { and all within it }
    function PrintScope(Scope: TScope): UnicodeString;
  end;

implementation

uses
  TypInfo, v8.globals, v8.regexp_flags, v8.runtime, v8.token;

const
  { all names are those that V8 writes, so that the two outputs can be compared }
  kModes: array[TVariableMode] of UnicodeString = ('LET', 'CONST', 'USING', 'AWAIT_USING', 'VAR', 'TEMPORARY',
    'DYNAMIC', 'DYNAMIC_GLOBAL', 'DYNAMIC_LOCAL', 'PRIVATE_METHOD', 'PRIVATE_SETTER_ONLY', 'PRIVATE_GETTER_ONLY',
    'PRIVATE_GETTER_AND_SETTER');
  kLocations: array[TVariableLocation] of UnicodeString = ('unallocated', 'parameter', 'local', 'context', 'lookup',
    'module', 'repl global');

{ --- text --- }

function TokenName(Token: TToken): UnicodeString;
begin
  Result := UnicodeString(GetEnumName(TypeInfo(TToken), Ord(Token)));
end;

function NumberText(Value: LongInt): UnicodeString;
begin
  Str(Value, Result);
end;

{ the address, as in V8 }
function PointerText(P: Pointer): UnicodeString;
begin
  Result := '(0x' + UnicodeString(HexStr(P)) + ')';
end;

{ Str gives 17 digits, and by these Value lies halfway between two numbers of six. Where is it in truth? Above 0 if it
  is more than that, 0 if it is just that }
function SideOfHalf(Value: Double; Exponent: LongInt): Double;
var
  Power, Product, A, B, C, D, T: Double;
begin
  if Exponent > 5 then
    Exit(0);
  Power := 1;
  { the value as if it had six digits before the point }
  while Exponent < 5 do
  begin
    Power := Power * 10;
    Inc(Exponent);
  end;
  if Power > 1e22 then
    Exit(0);
  { what was lost in Product, after Dekker }
  Product := Value * Power;
  T := Value * 134217729;
  A := T - (T - Value);
  B := Value - A;
  T := Power * 134217729;
  C := T - (T - Power);
  D := Power - C;
  Result := ((A * C - Product) + A * D + B * C) + B * D;
end;

{ as C writes it with %g: six digits, without the zeros at the end. What is halfway goes to an even digit }
function DoubleText(Value: Double): UnicodeString;
var
  S: ShortString;
  Digits, Sign: UnicodeString;
  I, Exponent, Code: LongInt;
  Side: Double;
begin
  { only NaN is another number than itself }
  if Value <> Value then
    Exit('nan');
  Sign := '';
  { -0 looks like 0 otherwise }
  if (Value < 0) or (Value = 0) and (1 / Value < 0) then
    Sign := '-';
  Value := Abs(Value);
  { only infinity minus itself is not 0 }
  if Value - Value <> 0 then
    Exit(Sign + 'inf');
  if Value = 0 then
    Exit(Sign + '0');
  { d.dddddddddddddddE+ddd }
  Str(Value:23, S);
  while S[1] = ' ' do
    Delete(S, 1, 1);
  I := Pos('E', S);
  Val(Copy(S, I + 1, 9), Exponent, Code);
  { the first six digits }
  Digits := UnicodeString(S[1]) + UnicodeString(Copy(S, 3, 5));
  { the seventh decides, if it is not a 5 }
  Side := Ord(S[8]) - Ord('5');
  { a 5 with nothing behind it could be rounded either way }
  if Side = 0 then
    if Copy(S, 9, I - 9) <> StringOfChar('0', I - 9) then
      Side := 1
    else
      Side := SideOfHalf(Value, Exponent);
  if (Side > 0) or (Side = 0) and Odd(Ord(S[7])) then
  begin
    I := 6;
    { 999999 becomes 100000, and one more in front }
    while (I > 0) and (Digits[I] = '9') do
    begin
      Digits[I] := '0';
      Dec(I);
    end;
    if I > 0 then
      Digits[I] := WideChar(Ord(Digits[I]) + 1)
    else
    begin
      Digits := '1';
      Inc(Exponent);
    end;
  end;
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do
    SetLength(Digits, Length(Digits) - 1);
  { too large or small to be written without an exponent }
  if (Exponent >= 6) or (Exponent < -4) then
  begin
    Result := Digits[1];
    if Length(Digits) > 1 then
      Result := Result + '.' + Copy(Digits, 2, MaxInt);
    if Exponent < 0 then
      Result := Result + 'e-'
    else
      Result := Result + 'e+';
    Exponent := Abs(Exponent);
    if Exponent < 10 then
      Result := Result + '0';
    Exit(Sign + Result + NumberText(Exponent));
  end;
  { the zeros in front of the point }
  while Length(Digits) <= Exponent do
    Digits := Digits + '0';
  if Exponent < 0 then
    Exit(Sign + '0.' + StringOfChar(WideChar('0'), -1 - Exponent) + Digits);
  Result := Sign + Copy(Digits, 1, Exponent + 1);
  if Length(Digits) > Exponent + 1 then
    Result := Result + '.' + Copy(Digits, Exponent + 2, MaxInt);
end;

procedure TAstPrinter.Print(const S: UnicodeString);
begin
  if S = '' then
    Exit;
  if FLength + Length(S) > Length(FText) then
    SetLength(FText, 2 * (FLength + Length(S)));
  Move(S[1], FText[FLength + 1], Length(S) * SizeOf(WideChar));
  Inc(FLength, Length(S));
end;

procedure TAstPrinter.Print(const S: UnicodeString; Number: LongInt);
begin
  Print(S);
  Print(NumberText(Number));
end;

procedure TAstPrinter.PrintIndented(const S: UnicodeString);
var
  I: LongInt;
{ a dot for each node that this one is in }
begin
  for I := 1 to FIndent do
    Print('. ');
  Print(S);
end;

procedure TAstPrinter.Enter(const S: UnicodeString; Position: LongInt);
begin
  PrintIndented(S);
  Print(' at ', Position);
  Print(#10);
  Inc(FIndent);
end;

procedure TAstPrinter.Enter(const S: UnicodeString);
begin
  PrintIndented(S);
  Print(#10);
  Inc(FIndent);
end;

procedure TAstPrinter.Leave;
begin
  Dec(FIndent);
end;

procedure TAstPrinter.PrintLiteral(Literal: TLiteral; Quote: Boolean);
var
  S: UnicodeString;
begin
  case Literal.LiteralType of
    TLiteralType.kString, TLiteralType.kConsString:
      begin
        if Literal.LiteralType = TLiteralType.kString then
          S := Literal.AsRawString.Text
        else
          S := Literal.AsConsString.Text;
        if Quote then
          S := '"' + S + '"';
      end;
    TLiteralType.kSmi: S := NumberText(Literal.SmiValue);
    TLiteralType.kHeapNumber: S := DoubleText(Literal.AsNumber);
    TLiteralType.kBigInt: S := Literal.AsRawString.Text + 'n';
    TLiteralType.kNull: S := 'null';
    TLiteralType.kUndefined: S := 'undefined';
    TLiteralType.kTheHole: S := 'the hole';
  else
    if Literal.BooleanValue then
      S := 'true'
    else
      S := 'false';
  end;
  Print(S);
end;

procedure TAstPrinter.PrintLiteralIndented(const Info: UnicodeString; Literal: TLiteral; Quote: Boolean);
begin
  PrintIndented(Info);
  Print(' ');
  PrintLiteral(Literal, Quote);
  Print(#10);
end;

procedure TAstPrinter.PrintLiteralIndented(const Info, Value: UnicodeString; Quote: Boolean);
begin
  PrintIndented(Info);
  if Quote then
    Print(' "' + Value + '"'#10)
  else
    Print(' ' + Value + #10);
end;

{ as there can be several with a name, its address is written too }
procedure TAstPrinter.PrintVariable(const Info: UnicodeString; Variable: TVariable; Name: TAstRawString);
var
  S: UnicodeString;
begin
  if Variable = nil then
  begin
    PrintLiteralIndented(Info, Name.Text, True);
    Exit;
  end;
  S := Info + ' ' + PointerText(Variable) + ' (mode = ' + kModes[Variable.Mode] + ', assigned = ';
  if Variable.MaybeAssigned = TMaybeAssignedFlag.kMaybeAssigned then
    S := S + 'true)'
  else
    S := S + 'false)';
  PrintLiteralIndented(S, Name.Text, True);
end;

{ --- the tree --- }

function ConsText(S: TAstConsString): UnicodeString;
begin
  if S = nil then
    Result := ''
  else
    Result := S.Text;
end;

{ begins with what is known of the function itself }
function TAstPrinter.PrintProgram(Literal: TFunctionLiteral): UnicodeString;
var
  I: LongInt;
  Scope: TDeclarationScope;
begin
  FLength := 0;
  FIndent := 0;
  { parameters and declarations stand in the scope }
  Scope := Literal.Scope;
  Enter('FUNC', Literal.Position);
  PrintIndented('KIND');
  Print(' ', Ord(Literal.Kind));
  Print(#10);
  PrintIndented('LITERAL ID');
  Print(' ', Literal.FunctionLiteralId);
  Print(#10);
  PrintIndented('SUSPEND COUNT');
  Print(' ', Literal.SuspendCount);
  Print(#10);
  PrintLiteralIndented('NAME', ConsText(Literal.RawName), True);
  if Literal.InferredName <> nil then
    PrintLiteralIndented('INFERRED NAME', Literal.InferredName.Text, True);
  if Literal.RequiresInstanceMembersInitializer then
    Print(' REQUIRES INSTANCE FIELDS INITIALIZER'#10);
  if Scope.ClassScopeHasPrivateBrand then
    Print(' CLASS SCOPE HAS PRIVATE BRAND'#10);
  if Literal.HasStaticPrivateMethodsOrAccessors then
    Print(' HAS STATIC PRIVATE METHODS'#10);
  if Scope.ParameterCount > 0 then
  begin
    Enter('PARAMS');
    for I := 0 to Scope.ParameterCount - 1 do
      PrintVariable('VAR', Scope.Parameters[I], Scope.Parameters[I].Name);
    Leave;
  end;
  if Scope.Declarations.Count > 0 then
  begin
    Enter('DECLS');
    for I := 0 to Scope.Declarations.Count - 1 do
      Visit(Scope.Declarations[I]);
    Leave;
  end;
  PrintStatements(Literal.Body);
  Leave;
  Result := Copy(FText, 1, FLength);
end;

procedure TAstPrinter.Visit(Node: TAstNode);
begin
  { these are no statements, and written on one line }
  if Node.NodeType = TNodeType.kVariableDeclaration then
    PrintVariable('VARIABLE', TDeclaration(Node).Variable, TDeclaration(Node).Variable.Name)
  else if Node.NodeType = TNodeType.kFunctionDeclaration then
  begin
    PrintIndented('FUNCTION "' + TDeclaration(Node).Variable.Name.Text + '" = function ' +
      ConsText(TFunctionDeclaration(Node).FunctionLiteral.RawName));
    Print(#10);
  end
  else if Node is TStatement then
    VisitStatement(TStatement(Node))
  else
    VisitExpression(TExpression(Node));
end;

{ a part with its own heading, if it is there }
procedure TAstPrinter.PrintNamed(const Name: UnicodeString; Node: TAstNode);
begin
  if Node = nil then
    Exit;
  Enter(Name, Node.Position);
  Visit(Node);
  Leave;
end;

procedure TAstPrinter.PrintStatements(const Statements: TStatementList);
var
  I: LongInt;
begin
  for I := 0 to Statements.Count - 1 do
    VisitStatement(Statements[I]);
end;

procedure TAstPrinter.PrintExpressions(const Expressions: TExpressionList);
var
  I: LongInt;
begin
  for I := 0 to Expressions.Count - 1 do
    VisitExpression(Expressions[I]);
end;

{ all have a line of their own, and what is within them further to the right }
procedure TAstPrinter.VisitStatement(Node: TStatement);
var
  I: LongInt;
  Loop: TForEachStatement;
  Clause: TCaseClause;
  Elements: ^TClassStaticElementList;
begin
  case Node.NodeType of
    TNodeType.kSloppyBlockFunctionStatement:
      begin
        VisitStatement(TSloppyBlockFunctionStatement(Node).Statement);
        Exit;
      end;
    TNodeType.kBlock:
      begin
        if TBlock(Node).IgnoreCompletionValue then
          Enter('BLOCK NOCOMPLETIONS', Node.Position)
        else
          Enter('BLOCK', Node.Position);
        PrintStatements(TBlock(Node).Statements);
      end;
    TNodeType.kExpressionStatement:
      begin
        Enter('EXPRESSION STATEMENT', Node.Position);
        VisitExpression(TExpressionStatement(Node).Expression);
      end;
    TNodeType.kEmptyStatement:
      Enter('EMPTY', Node.Position);
    TNodeType.kIfStatement:
      begin
        Enter('IF', Node.Position);
        PrintNamed('CONDITION', TIfStatement(Node).Condition);
        PrintNamed('THEN', TIfStatement(Node).ThenStatement);
        if TIfStatement(Node).HasElseStatement then
          PrintNamed('ELSE', TIfStatement(Node).ElseStatement);
      end;
    TNodeType.kContinueStatement:
      Enter('CONTINUE', Node.Position);
    TNodeType.kBreakStatement:
      Enter('BREAK', Node.Position);
    TNodeType.kReturnStatement:
      begin
        Enter('RETURN', Node.Position);
        VisitExpression(TReturnStatement(Node).Expression);
      end;
    TNodeType.kWithStatement:
      begin
        Enter('WITH', Node.Position);
        PrintNamed('OBJECT', TWithStatement(Node).Expression);
        PrintNamed('BODY', TWithStatement(Node).Statement);
      end;
    TNodeType.kSwitchStatement:
      begin
        Enter('SWITCH', Node.Position);
        PrintNamed('TAG', TSwitchStatement(Node).Tag);
        for I := 0 to TSwitchStatement(Node).Cases.Count - 1 do
        begin
          Clause := TSwitchStatement(Node).Cases[I];
          if Clause.CaseLabel = nil then
            Enter('DEFAULT')
          else
          begin
            Enter('CASE');
            VisitExpression(Clause.CaseLabel);
          end;
          PrintStatements(Clause.Statements);
          Leave;
        end;
      end;
    TNodeType.kDoWhileStatement:
      begin
        Enter('DO', Node.Position);
        PrintNamed('BODY', TDoWhileStatement(Node).Body);
        PrintNamed('COND', TDoWhileStatement(Node).Condition);
      end;
    TNodeType.kWhileStatement:
      begin
        Enter('WHILE', Node.Position);
        PrintNamed('COND', TWhileStatement(Node).Condition);
        PrintNamed('BODY', TWhileStatement(Node).Body);
      end;
    TNodeType.kForStatement:
      begin
        Enter('FOR', Node.Position);
        PrintNamed('INIT', TForStatement(Node).Init);
        PrintNamed('COND', TForStatement(Node).Condition);
        PrintNamed('BODY', TForStatement(Node).Body);
        PrintNamed('NEXT', TForStatement(Node).Next);
      end;
    TNodeType.kForInStatement, TNodeType.kForOfStatement:
      begin
        Loop := TForEachStatement(Node);
        if Node.NodeType = TNodeType.kForInStatement then
        begin
          Enter('FOR IN', Node.Position);
          PrintNamed('FOR', Loop.Each);
          PrintNamed('IN', Loop.Subject);
        end
        else
        begin
          Enter('FOR OF', Node.Position);
          if TForOfStatement(Node).IsAsync then
            PrintNamed('FOR AWAIT', Loop.Each)
          else
            PrintNamed('FOR', Loop.Each);
          PrintNamed('OF', Loop.Subject);
        end;
        PrintNamed('BODY', Loop.Body);
      end;
    TNodeType.kTryCatchStatement:
      VisitTryCatch(TTryCatchStatement(Node));
    TNodeType.kTryFinallyStatement:
      begin
        Enter('TRY FINALLY', Node.Position);
        PrintNamed('TRY', TTryFinallyStatement(Node).TryBlock);
        PrintNamed('FINALLY', TTryFinallyStatement(Node).FinallyBlock);
      end;
    TNodeType.kDebuggerStatement:
      Enter('DEBUGGER', Node.Position);
    TNodeType.kInitializeClassMembersStatement:
      begin
        Enter('INITIALIZE CLASS MEMBERS', Node.Position);
        PrintClassProperties(TInitializeClassMembersStatement(Node).Fields);
      end;
  else
    Enter('INITIALIZE CLASS STATIC ELEMENTS', Node.Position);
    Elements := @TInitializeClassStaticElementsStatement(Node).Elements;
    for I := 0 to Elements.Count - 1 do
      if Elements^[I].ClassProperty <> nil then
        PrintClassProperty(Elements^[I].ClassProperty)
      else
        PrintNamed('STATIC BLOCK', Elements^[I].StaticBlock);
  end;
  Leave;
end;

procedure TAstPrinter.VisitTryCatch(Node: TTryCatchStatement);
const
  kPredictions: array[TCatchPrediction] of UnicodeString = ('UNCAUGHT', 'CAUGHT', 'PROMISE', 'ASYNC_AWAIT',
    'UNCAUGHT_ASYNC_AWAIT');
var
  Variable: TVariable;
begin
  Enter('TRY CATCH', Node.Position);
  PrintNamed('TRY', Node.TryBlock);
  PrintIndented('CATCH PREDICTION ' + kPredictions[Node.GetCatchPrediction(TCatchPrediction.UNCAUGHT)]);
  Print(#10);
  if Node.Scope <> nil then
  begin
    Variable := Node.Scope.CatchVariable;
    PrintVariable('CATCHVAR', Variable, Variable.Name);
  end;
  PrintNamed('CATCH', Node.CatchBlock);
end;

procedure TAstPrinter.VisitExpression(Node: TExpression);
var
  I: LongInt;
  Flag: TRegExpFlag;
begin
  case Node.NodeType of
    TNodeType.kLiteral:
      begin
        PrintLiteralIndented('LITERAL', TLiteral(Node), True);
        Exit;
      end;
    TNodeType.kVariableProxy:
      begin
        VisitVariableProxy(TVariableProxy(Node));
        Exit;
      end;
    TNodeType.kFunctionLiteral:
      begin
        Enter('FUNC LITERAL', Node.Position);
        PrintIndented('LITERAL ID');
        Print(' ', TFunctionLiteral(Node).FunctionLiteralId);
        Print(#10);
        PrintLiteralIndented('NAME', ConsText(TFunctionLiteral(Node).RawName), False);
        PrintLiteralIndented('INFERRED NAME', ConsText(TFunctionLiteral(Node).InferredName), False);
      end;
    TNodeType.kClassLiteral:
      VisitClassLiteral(TClassLiteral(Node));
    TNodeType.kConditionalChain:
      VisitConditionalChain(TConditionalChain(Node));
    TNodeType.kConditional:
      begin
        Enter('CONDITIONAL', Node.Position);
        PrintNamed('CONDITION', TConditional(Node).Condition);
        PrintNamed('THEN', TConditional(Node).ThenExpression);
        PrintNamed('ELSE', TConditional(Node).ElseExpression);
      end;
    TNodeType.kRegExpLiteral:
      begin
        Enter('REGEXP LITERAL', Node.Position);
        PrintLiteralIndented('PATTERN', TRegExpLiteral(Node).Pattern.Text, False);
        PrintIndented('FLAGS ');
        for Flag := Low(TRegExpFlag) to High(TRegExpFlag) do
          if Flag in TRegExpLiteral(Node).Flags then
            Print(kRegExpFlagLetters[Flag]);
        Print(#10);
      end;
    TNodeType.kObjectLiteral:
      begin
        Enter('OBJ LITERAL', Node.Position);
        for I := 0 to TObjectLiteral(Node).Properties.Count - 1 do
          PrintObjectProperty(TObjectLiteral(Node).Properties[I]);
      end;
    TNodeType.kArrayLiteral:
      begin
        Enter('ARRAY LITERAL', Node.Position);
        if TArrayLiteral(Node).Values.Count > 0 then
        begin
          Enter('VALUES', Node.Position);
          PrintExpressions(TArrayLiteral(Node).Values);
          Leave;
        end;
      end;
    TNodeType.kAssignment, TNodeType.kCompoundAssignment:
      begin
        Enter(TokenName(TAssignment(Node).Op), Node.Position);
        VisitExpression(TAssignment(Node).Target);
        VisitExpression(TAssignment(Node).Value);
      end;
    TNodeType.kYield, TNodeType.kYieldStar, TNodeType.kAwait:
      begin
        if Node.NodeType = TNodeType.kYield then
          Enter('YIELD', Node.Position)
        else if Node.NodeType = TNodeType.kAwait then
          Enter('AWAIT', Node.Position)
        else
          Enter('YIELD_STAR', Node.Position);
        VisitExpression(TSuspend(Node).Expression);
      end;
    TNodeType.kThrow:
      begin
        Enter('THROW', Node.Position);
        VisitExpression(TThrow(Node).Exception);
      end;
    TNodeType.kOptionalChain:
      begin
        Enter('OPTIONAL_CHAIN', Node.Position);
        VisitExpression(TOptionalChain(Node).Expression);
      end;
    TNodeType.kProperty:
      VisitProperty(TProperty(Node));
    TNodeType.kCall:
      begin
        Enter('CALL');
        VisitExpression(TCall(Node).Expression);
        PrintExpressions(TCall(Node).Arguments);
      end;
    TNodeType.kCallNew:
      begin
        Enter('CALL NEW', Node.Position);
        VisitExpression(TCallNew(Node).Expression);
        PrintExpressions(TCallNew(Node).Arguments);
      end;
    TNodeType.kCallRuntime:
      begin
        Enter('CALL RUNTIME ' + UnicodeString(AnsiString(kRuntimeFunctions[TCallRuntime(Node).FunctionId].Name)),
          Node.Position);
        PrintExpressions(TCallRuntime(Node).Arguments);
      end;
    TNodeType.kUnaryOperation:
      begin
        Enter(TokenName(TUnaryOperation(Node).Op), Node.Position);
        VisitExpression(TUnaryOperation(Node).Expression);
      end;
    TNodeType.kCountOperation:
      begin
        if TCountOperation(Node).IsPrefix then
          Enter('PRE ' + TokenName(TCountOperation(Node).Op), Node.Position)
        else
          Enter('POST ' + TokenName(TCountOperation(Node).Op), Node.Position);
        VisitExpression(TCountOperation(Node).Expression);
      end;
    TNodeType.kBinaryOperation:
      begin
        Enter(TokenName(TBinaryOperation(Node).Op), Node.Position);
        VisitExpression(TBinaryOperation(Node).Left);
        VisitExpression(TBinaryOperation(Node).Right);
      end;
    TNodeType.kNaryOperation:
      begin
        Enter(TokenName(TNaryOperation(Node).Op), Node.Position);
        VisitExpression(TNaryOperation(Node).First);
        for I := 0 to TNaryOperation(Node).Subsequent.Count - 1 do
          VisitExpression(TNaryOperation(Node).Subsequent[I].Expression);
      end;
    TNodeType.kCompareOperation:
      begin
        Enter(TokenName(TCompareOperation(Node).Op), Node.Position);
        VisitExpression(TCompareOperation(Node).Left);
        VisitExpression(TCompareOperation(Node).Right);
      end;
    TNodeType.kSpread:
      begin
        Enter('SPREAD', Node.Position);
        VisitExpression(TSpread(Node).Expression);
      end;
    TNodeType.kEmptyParentheses:
      Enter('()', Node.Position);
    TNodeType.kGetTemplateObject:
      Enter('GET-TEMPLATE-OBJECT', Node.Position);
    TNodeType.kTemplateLiteral:
      VisitTemplateLiteral(TTemplateLiteral(Node));
    TNodeType.kImportCallExpression:
      begin
        Enter('IMPORT-CALL', Node.Position);
        PrintIndented('PHASE');
        Print(' ', Ord(TImportCallExpression(Node).Phase));
        Print(#10);
        VisitExpression(TImportCallExpression(Node).Specifier);
        if TImportCallExpression(Node).ImportOptions <> nil then
          VisitExpression(TImportCallExpression(Node).ImportOptions);
      end;
    TNodeType.kThisExpression:
      Enter('THIS-EXPRESSION', Node.Position);
    TNodeType.kSuperPropertyReference:
      Enter('SUPER-PROPERTY-REFERENCE', Node.Position);
    TNodeType.kSuperCallReference:
      Enter('SUPER-CALL-REFERENCE', Node.Position);
    TNodeType.kSuperCallForwardArgs:
      begin
        Enter('SUPER FORWARD-VARARGS', Node.Position);
        VisitExpression(TSuperCallForwardArgs(Node).Expression);
      end;
  else
    Enter('FAILURE', Node.Position);
  end;
  Leave;
end;

{ also what the parser has added to a class }
procedure TAstPrinter.VisitClassLiteral(Node: TClassLiteral);
var
  Scope: TScope;
begin
  Enter('CLASS LITERAL', Node.Position);
  PrintLiteralIndented('NAME', ConsText(Node.ConstructorFunction.RawName), False);
  PrintNamed('EXTENDS', Node.Extends);
  Scope := Node.ConstructorFunction.Scope.OuterScope;
  if Scope.IsClassScope and (Scope.AsClassScope.Brand <> nil) then
    PrintVariable('BRAND', Scope.AsClassScope.Brand, Scope.AsClassScope.Brand.Name);
  PrintNamed('STATIC INITIALIZER', Node.StaticInitializer);
  PrintNamed('INSTANCE MEMBERS INITIALIZER', Node.InstanceMembersInitializerFunction);
  PrintClassProperties(Node.PrivateMembers);
  PrintClassProperties(Node.PublicMembers);
end;

procedure TAstPrinter.PrintClassProperties(const List: TClassPropertyList);
var
  I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    PrintClassProperty(List[I]);
end;

procedure TAstPrinter.PrintClassProperty(Each: TClassLiteralProperty);
const
  kKinds: array[TClassLiteralPropertyKind] of UnicodeString = ('METHOD', 'GETTER', 'SETTER', 'FIELD');
var
  S: UnicodeString;
begin
  S := 'PROPERTY';
  if Each.IsStatic then
    S := S + ' - STATIC';
  if Each.IsPrivate then
    S := S + ' - PRIVATE - '
  else
    S := S + ' - PUBLIC - ';
  Enter(S + kKinds[Each.Kind]);
  PrintNamed('KEY', Each.Key);
  PrintNamed('VALUE', Each.Value);
  Leave;
end;

procedure TAstPrinter.PrintObjectProperty(Each: TObjectLiteralProperty);
const
  kKinds: array[TObjectLiteralPropertyKind] of UnicodeString = ('CONSTANT', 'COMPUTED', 'MATERIALIZED_LITERAL',
    'GETTER', 'SETTER', 'PROTOTYPE', 'SPREAD');
var
  S: UnicodeString;
begin
  S := 'PROPERTY - ' + kKinds[Each.Kind];
  { there is another one behind it with this name }
  if not Each.EmitStore then
    if Each.IsFirstInstanceOfKey then
      S := S + ' (no emit store, first instance, last at ' + NumberText(Each.LastInstanceIndex) + ')'
    else
      S := S + ' (no emit store)';
  Enter(S);
  PrintNamed('KEY', Each.Key);
  PrintNamed('VALUE', Each.Value);
  Leave;
end;

{ the first condition is not an else }
procedure TAstPrinter.VisitConditionalChain(Node: TConditionalChain);
var
  I: LongInt;
begin
  Enter('CONDITIONAL_CHAIN', Node.Position);
  PrintNamed('CONDITION', Node.Entries[0].Condition);
  PrintNamed('THEN', Node.Entries[0].ThenExpression);
  for I := 1 to Node.Entries.Count - 1 do
  begin
    Enter('ELSE IF', Node.Entries[I].ConditionPosition);
    PrintNamed('CONDITION', Node.Entries[I].Condition);
    PrintNamed('THEN', Node.Entries[I].ThenExpression);
    Leave;
  end;
  PrintNamed('ELSE', Node.ElseExpression);
end;

{ a name in the tree, with the place of its variable }
procedure TAstPrinter.VisitVariableProxy(Node: TVariableProxy);
var
  S: UnicodeString;
begin
  if not Node.IsResolved then
  begin
    PrintVariable('VAR PROXY unresolved', nil, Node.Name);
    Exit;
  end;
  { those in a place of their own have a number }
  S := 'VAR PROXY ' + kLocations[Node.Variable.Location];
  if Node.Variable.Location in [TVariableLocation.PARAMETER, TVariableLocation.LOCAL, TVariableLocation.CONTEXT,
    TVariableLocation.REPL_GLOBAL] then
    S := S + '[' + NumberText(Node.Variable.Index) + ']';
  PrintVariable(S, Node.Variable, Node.Name);
end;

procedure TAstPrinter.VisitProperty(Node: TProperty);
begin
  Enter('PROPERTY', Node.Position);
  VisitExpression(Node.Obj);
  { the name in a.b is no value of its own }
  case TProperty.GetAssignType(Node) of
    TAssignType.NAMED_PROPERTY, TAssignType.NAMED_SUPER_PROPERTY:
      PrintLiteralIndented('NAME', TLiteral(Node.Key), False);
    TAssignType.PRIVATE_METHOD:
      PrintNamed('PRIVATE_METHOD', Node.Key);
    TAssignType.PRIVATE_GETTER_ONLY:
      PrintNamed('PRIVATE_GETTER_ONLY', Node.Key);
    TAssignType.PRIVATE_SETTER_ONLY:
      PrintNamed('PRIVATE_SETTER_ONLY', Node.Key);
    TAssignType.PRIVATE_GETTER_AND_SETTER:
      PrintNamed('PRIVATE_GETTER_AND_SETTER', Node.Key);
  else
    PrintNamed('KEY', Node.Key);
  end;
end;

procedure TAstPrinter.VisitTemplateLiteral(Node: TTemplateLiteral);
var
  I: LongInt;
begin
  Enter('TEMPLATE-LITERAL', Node.Position);
  for I := 0 to Node.StringParts.Count - 1 do
  begin
    if not Node.StringParts[I].IsEmpty then
      PrintLiteralIndented('SPAN', Node.StringParts[I].Text, True);
    if I < Node.Substitutions.Count then
      PrintNamed('EXPR', Node.Substitutions[I]);
  end;
end;

{ --- scopes --- }

procedure TAstPrinter.Spaces(Count: LongInt; const S: UnicodeString);
begin
  Print(StringOfChar(WideChar(' '), Count));
  Print(S);
end;

{ hidden ones without a name are told apart by their addresses }
procedure TAstPrinter.PrintName(Variable: TVariable);
begin
  if Variable.Name.IsEmpty then
    Print('.' + PointerText(Variable))
  else
    Print(Variable.Name.Text);
end;

{ with all that is known about it as a comment behind it }
procedure TAstPrinter.PrintVar(Indent: LongInt; Variable: TVariable);
var
  HasComma: Boolean;

  procedure Add(const S: UnicodeString);
  begin
    if HasComma then
      Print(', ');
    Print(S);
    HasComma := True;
  end;

{ the first one needs no comma }
begin
  Spaces(Indent, kModes[Variable.Mode] + ' ');
  PrintName(Variable);
  Print(';  // ' + PointerText(Variable) + ' ');
  HasComma := not Variable.IsUnallocated;
  if HasComma then
    Print(kLocations[Variable.Location]);
  if Variable.Location in [TVariableLocation.PARAMETER, TVariableLocation.LOCAL, TVariableLocation.CONTEXT,
    TVariableLocation.REPL_GLOBAL] then
    Print('[' + NumberText(Variable.Index) + ']');
  if Variable.HasForcedContextAllocation then
    Add('forced context allocation');
  if Variable.MaybeAssigned = TMaybeAssignedFlag.kNotAssigned then
    Add('never assigned');
  if not Variable.IsUsed then
    Add('never used');
  if (Variable.InitializationFlag = TInitializationFlag.kNeedsInitialization) and not Variable.BindingNeedsInit then
    Add('hole initialization elided');
  if Variable.InitializerPosition <> kNoSourcePosition then
    Add('init: ' + NumberText(Variable.InitializerPosition));
  Print(#10);
end;

{ those that belong together, with a line above them if there are any }
procedure TAstPrinter.PrintMap(Indent: LongInt; const Caption: UnicodeString; const Map: TVariableMap;
  Dynamic: Boolean; FunctionVariable: TVariable);
var
  I: LongInt;
  HasCaption: Boolean;
begin
  HasCaption := False;
  for I := 0 to Map.Count - 1 do
  begin
    { neither those of the other sort, nor those that nobody uses }
    if (Map[I] = FunctionVariable) or (IsDynamicVariableMode(Map[I].Mode) <> Dynamic) or
      not Map[I].IsUsed and Map[I].IsUnallocated then
      Continue;
    if not HasCaption then
      Spaces(Indent, Caption);
    HasCaption := True;
    PrintVar(Indent, Map[I]);
  end;
end;

{ the word for the kind of scope }
function ScopeHeader(Scope: TScope): UnicodeString;
var
  Kind: TFunctionKind;
begin
  case Scope.ScopeType of
    TScopeType.EVAL_SCOPE: Result := 'eval';
    TScopeType.MODULE_SCOPE: Result := 'module';
    TScopeType.REPL_MODE_SCOPE: Result := 'repl';
    TScopeType.SCRIPT_SCOPE: Result := 'global';
    TScopeType.CATCH_SCOPE: Result := 'catch';
    TScopeType.CLASS_SCOPE: Result := 'class';
    TScopeType.WITH_SCOPE: Result := 'with';
    TScopeType.BLOCK_SCOPE:
      if Scope.IsDeclarationScope then
        Result := 'varblock'
      else
        Result := 'block';
  else
    Kind := Scope.AsDeclarationScope.FunctionKind;
    if IsGeneratorFunction(Kind) then
      Result := 'function*'
    else if IsAsyncFunction(Kind) then
      Result := 'async function'
    else if IsArrowFunction(Kind) then
      Result := 'arrow'
    else
      Result := 'function';
  end;
end;

procedure TAstPrinter.PrintDeclarationScope(Indent: LongInt; Scope: TDeclarationScope);
begin
  { only what is not as usual is written }
  if Scope.ShouldEagerCompile then
    Spaces(Indent, '// will be compiled'#10);
  if Scope.NeedsPrivateNameContextChainRecalc then
    Spaces(Indent, '// needs #-name context chain recalc'#10);
  if Scope.FunctionKind = TFunctionKind.kModuleWithTopLevelAwait then
    Spaces(Indent, '// AsyncModule'#10)
  else
    Spaces(Indent, '// ' + Copy(UnicodeString(GetEnumName(TypeInfo(TFunctionKind), Ord(Scope.FunctionKind))), 2,
      MaxInt) + #10);
  if Scope.ClassScopeHasPrivateBrand then
    Spaces(Indent, '// class scope has private brand'#10);
end;

{ the names with #, and the two hidden variables }
procedure TAstPrinter.PrintClassScope(Indent: LongInt; Scope: TClassScope);
var
  S: UnicodeString;
begin
  PrintMap(Indent, '// private name vars:'#10, Scope.PrivateNames, False, nil);
  if Scope.Brand <> nil then
  begin
    Spaces(Indent, '// brand var:'#10);
    PrintVar(Indent, Scope.Brand);
  end;
  if Scope.ClassVariable = nil then
    Exit;
  S := '// class var, ';
  { used or unused }
  if not Scope.ClassVariable.IsUsed then
    S := S + 'un';
  S := S + 'used, ';
  if not Scope.ShouldSaveClassVariable then
    S := S + 'not ';
  Spaces(Indent, S + 'saved:'#10);
  PrintVar(Indent, Scope.ClassVariable);
end;

{ looks like a script, with a scope as a block }
procedure TAstPrinter.PrintOneScope(Scope: TScope; Indent: LongInt);
var
  FunctionVariable: TVariable;
  Inner, I: LongInt;
  HasCaption: Boolean;
  Each: TScope;
begin
  Inner := Indent + 2;
  Spaces(Indent, ScopeHeader(Scope));
  if (Scope.ScopeName <> nil) and not Scope.ScopeName.IsEmpty then
    Print(' ' + Scope.ScopeName.Text);
  FunctionVariable := nil;
  if Scope.IsFunctionScope then
  begin
    Print(' (');
    for I := 0 to Scope.AsDeclarationScope.Parameters.Count - 1 do
    begin
      if I > 0 then
        Print(', ');
      PrintName(Scope.AsDeclarationScope.Parameters[I]);
    end;
    Print(')');
    FunctionVariable := Scope.AsDeclarationScope.FunctionVariable;
  end;
  Print(' { // ' + PointerText(Scope) + ' (' + NumberText(Scope.StartPosition) + ', ' +
    NumberText(Scope.EndPosition) + ')'#10);
  if Scope.IsHidden then
    Spaces(Inner, '// is hidden'#10);
  if FunctionVariable <> nil then
    Spaces(Inner, '// (local) function name: ' + FunctionVariable.Name.Text + #10);
  if Scope.LanguageMode = TLanguageMode.kStrict then
    Spaces(Inner, '// strict mode scope'#10);
  if Scope.IsDeclarationScope and Scope.SloppyEvalCanExtendVars then
    Spaces(Inner, '// scope calls sloppy ''eval'''#10);
  if Scope.PrivateNameLookupSkipsOuterClass then
    Spaces(Inner, '// scope skips outer class for #-names'#10);
  if Scope.InnerScopeCallsEval then
    Spaces(Inner, '// inner scope calls ''eval'''#10);
  if Scope.IsHoistedInContext then
    Spaces(Inner, '// is hoisted in context'#10);
  if Scope.IsDeclarationScope then
    PrintDeclarationScope(Inner, Scope.AsDeclarationScope);
  if Scope.StackSlotCount > 0 then
    Spaces(Inner, '// ' + NumberText(Scope.StackSlotCount) + ' stack slots'#10);
  if Scope.HeapSlotCount > 0 then
    Spaces(Inner, '// ' + NumberText(Scope.HeapSlotCount) + ' heap slots'#10);
  if FunctionVariable <> nil then
  { it is in no other list }
  begin
    Spaces(Inner, '// function var:'#10);
    PrintVar(Inner, FunctionVariable);
  end;
  HasCaption := False;
  for I := 0 to Scope.Locals.Count - 1 do
    if Scope.Locals[I].Mode = TVariableMode.kTemporary then
    begin
      if not HasCaption then
        Spaces(Inner, '// temporary vars:'#10);
      HasCaption := True;
      PrintVar(Inner, Scope.Locals[I]);
    end;
  PrintMap(Inner, '// local vars:'#10, Scope.Variables, False, FunctionVariable);
  PrintMap(Inner, '// dynamic vars:'#10, Scope.Variables, True, FunctionVariable);
  if Scope.IsClassScope then
    PrintClassScope(Inner, Scope.AsClassScope);
  { the last one that was made comes first, as in V8 }
  Each := Scope.InnerScope;
  while Each <> nil do
  begin
    Print(#10);
    PrintOneScope(Each, Inner);
    Each := Each.Sibling;
  end;
  Spaces(Indent, '}'#10);
end;

function TAstPrinter.PrintScope(Scope: TScope): UnicodeString;
begin
  FLength := 0;
  PrintOneScope(Scope, 0);
  Result := Copy(FText, 1, FLength);
end;

end.
