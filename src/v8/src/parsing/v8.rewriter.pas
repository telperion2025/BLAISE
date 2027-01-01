{ v8.rewriter - The value of a script or an eval, which is the one of its last statement that has one. Those statements
  are made into assignments to .result, which is returned at the end.
  After Chromium 150's v8/src/parsing/rewriter.*. Copyright 2011 the V8 project authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the parser asks which scripts need it. }
unit v8.rewriter;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.parser;

{ Value is .result, or nil if there is no statement with a value. It is only returned if this is no script of the
  console. False if the stack is too small }
function RewriteBody(Info: TParseInfo; Scope: TDeclarationScope; var Body: TStatementList;
  out Value: TExpression): Boolean;

implementation

uses
  v8.ast_value_factory, v8.globals, v8.token;

type
  { goes from the last statement to the first }
  TProcessor = class
  private
    FInfo: TParseInfo;
    FClosureScope: TDeclarationScope;
    FResult: TVariable;
    { what the last statement that was visited has become }
    FReplacement: TStatement;
    { FIsSet: what comes behind has a value in any case. FIsBreakable: but it may be left before }
    FResultAssigned, FIsSet, FIsBreakable, FHasStackOverflow: Boolean;
    procedure Visit(Node: TStatement);
    { .result = Value }
    function SetResult(Value: TExpression): TExpression;
    { before the statement .result becomes undefined }
    function AssignUndefinedBefore(Statement: TStatement): TStatement;
    { Target = Value }
    function Assignment(Target, Value: TVariable): TStatement;
    { itself, if a value is certain by now }
    function WithValue(Statement: TStatement; IsCertain: Boolean): TStatement;
    procedure VisitBlock(Node: TBlock);
    procedure VisitIf(Node: TIfStatement);
    procedure VisitLoop(Node: TIterationStatement);
    procedure VisitTryCatch(Node: TTryCatchStatement);
    procedure VisitTryFinally(Node: TTryFinallyStatement);
    procedure VisitSwitch(Node: TSwitchStatement);
  public
    procedure Process(var Statements: TStatementList);
  end;

function TProcessor.SetResult(Value: TExpression): TExpression;
begin
  FResultAssigned := True;
  Result := FInfo.NodeFactory.NewAssignment(TToken.kAssign, TVariableProxy.Create(FResult), Value, kNoSourcePosition);
end;

function TProcessor.AssignUndefinedBefore(Statement: TStatement): TStatement;
var
  Block: TBlock;
begin
  Block := TBlock.Create(False);
  Block.Statements.Add(TExpressionStatement.Create(SetResult(FInfo.NodeFactory.NewUndefinedLiteral(
    kNoSourcePosition)), kNoSourcePosition));
  Block.Statements.Add(Statement);
  Result := Block;
end;

function TProcessor.Assignment(Target, Value: TVariable): TStatement;
begin
  Result := TExpressionStatement.Create(FInfo.NodeFactory.NewAssignment(TToken.kAssign, TVariableProxy.Create(Target),
    TVariableProxy.Create(Value), kNoSourcePosition), kNoSourcePosition);
end;

{ a statement that may have no value gets undefined first }
function TProcessor.WithValue(Statement: TStatement; IsCertain: Boolean): TStatement;
begin
  if IsCertain then
    Result := Statement
  else
    Result := AssignUndefinedBefore(Statement);
  FIsSet := True;
end;

procedure TProcessor.Process(var Statements: TStatementList);
var
  I: LongInt;
begin
  I := Statements.Count - 1;
  { what comes before a value that is certain does not matter }
  while (I >= 0) and (FIsBreakable or not FIsSet) do
  begin
    Visit(Statements[I]);
    if FHasStackOverflow then
      Exit;
    Statements[I] := FReplacement;
    Dec(I);
  end;
end;

procedure TProcessor.Visit(Node: TStatement);
var
  Here: Byte;
begin
  { how deep this may go is limited, as for the parser }
  if FHasStackOverflow or (PtrUInt(@Here) < FInfo.StackLimit) then
  begin
    FHasStackOverflow := True;
    Exit;
  end;
  FReplacement := Node;
  case Node.NodeType of
    TNodeType.kBlock:
      VisitBlock(TBlock(Node));
    { the value of this one counts }
    TNodeType.kExpressionStatement:
      if not FIsSet then
      begin
        TExpressionStatement(Node).Expression := SetResult(TExpressionStatement(Node).Expression);
        FIsSet := True;
      end;
    TNodeType.kIfStatement:
      VisitIf(TIfStatement(Node));
    TNodeType.kDoWhileStatement, TNodeType.kWhileStatement, TNodeType.kForStatement, TNodeType.kForInStatement,
      TNodeType.kForOfStatement:
      VisitLoop(TIterationStatement(Node));
    TNodeType.kTryCatchStatement:
      VisitTryCatch(TTryCatchStatement(Node));
    TNodeType.kTryFinallyStatement:
      VisitTryFinally(TTryFinallyStatement(Node));
    TNodeType.kSwitchStatement:
      VisitSwitch(TSwitchStatement(Node));
    { the value of what was done before counts then }
    TNodeType.kContinueStatement, TNodeType.kBreakStatement:
      FIsSet := False;
    TNodeType.kWithStatement:
      begin
        Visit(TWithStatement(Node).Statement);
        TWithStatement(Node).Statement := FReplacement;
        FReplacement := WithValue(Node, FIsSet);
      end;
    TNodeType.kSloppyBlockFunctionStatement:
      begin
        Visit(TSloppyBlockFunctionStatement(Node).Statement);
        TSloppyBlockFunctionStatement(Node).Statement := FReplacement;
        FReplacement := Node;
      end;
    { nothing behind it matters }
    TNodeType.kReturnStatement:
      FIsSet := True;
  else
  end;
end;

procedure TProcessor.VisitBlock(Node: TBlock);
var
  WasBreakable: Boolean;
begin
  { declarations have no value }
  if Node.IgnoreCompletionValue then
    Exit;
  WasBreakable := FIsBreakable;
  FIsBreakable := FIsBreakable or Node.IsBreakable;
  Process(Node.Statements);
  FIsBreakable := WasBreakable;
  FReplacement := Node;
end;

{ a value is only certain if both ways have one }
procedure TProcessor.VisitIf(Node: TIfStatement);
var
  IsSetAfter, IsSetInThen: Boolean;
begin
  IsSetAfter := FIsSet;
  Visit(Node.ThenStatement);
  Node.ThenStatement := FReplacement;
  IsSetInThen := FIsSet;
  FIsSet := IsSetAfter;
  Visit(Node.ElseStatement);
  Node.ElseStatement := FReplacement;
  FReplacement := WithValue(Node, IsSetInThen and FIsSet);
end;

{ the body may never be run }
procedure TProcessor.VisitLoop(Node: TIterationStatement);
var
  WasBreakable: Boolean;
begin
  WasBreakable := FIsBreakable;
  FIsBreakable := True;
  Visit(Node.Body);
  Node.Body := FReplacement;
  FIsBreakable := WasBreakable;
  FReplacement := WithValue(Node, False);
end;

{ a value is only certain if both blocks have one }
procedure TProcessor.VisitTryCatch(Node: TTryCatchStatement);
var
  IsSetAfter, IsSetInTry: Boolean;
begin
  IsSetAfter := FIsSet;
  Visit(Node.TryBlock);
  IsSetInTry := FIsSet;
  FIsSet := IsSetAfter;
  Visit(Node.CatchBlock);
  FReplacement := WithValue(Node, IsSetInTry and FIsSet);
end;

procedure TProcessor.VisitTryFinally(Node: TTryFinallyStatement);
var
  Backup: TVariable;
begin
  if FIsBreakable then
  begin
    { finally only has a value if a break or continue leaves it. Otherwise the one from before is taken again }
    FIsSet := True;
    Visit(Node.FinallyBlock);
    if FHasStackOverflow then
      Exit;
    if FIsSet then
    begin
      Backup := FClosureScope.NewTemporary(FInfo.Factory[TAstString.kDotResultString]);
      Node.FinallyBlock.Statements.InsertAt(0, Assignment(Backup, FResult));
      Node.FinallyBlock.Statements.Add(Assignment(FResult, Backup));
    end
    else
      Node.FinallyBlock.Statements.InsertAt(0, TExpressionStatement.Create(SetResult(
        FInfo.NodeFactory.NewUndefinedLiteral(kNoSourcePosition)), kNoSourcePosition));
    FIsSet := False;
  end;
  Visit(Node.TryBlock);
  FReplacement := WithValue(Node, FIsSet);
end;

{ cases go on into the next one, so all are looked at from the last to the first }
procedure TProcessor.VisitSwitch(Node: TSwitchStatement);
var
  WasBreakable: Boolean;
  I: LongInt;
begin
  WasBreakable := FIsBreakable;
  FIsBreakable := True;
  for I := Node.Cases.Count - 1 downto 0 do
    Process(Node.Cases[I].Statements);
  FIsBreakable := WasBreakable;
  FReplacement := WithValue(Node, False);
end;

function RewriteBody(Info: TParseInfo; Scope: TDeclarationScope; var Body: TStatementList;
  out Value: TExpression): Boolean;
var
  Processor: TProcessor;
begin
  Value := nil;
  if Body.Count = 0 then
    Exit(True);
  Processor := TProcessor.Create;
  Processor.FInfo := Info;
  Processor.FClosureScope := Scope;
  Processor.FResult := Scope.NewTemporary(Info.Factory[TAstString.kDotResultString]);
  Processor.Process(Body);
  Result := not Processor.FHasStackOverflow;
  if Result and Processor.FResultAssigned then
  begin
    Value := TVariableProxy.Create(Processor.FResult);
    { in the console the value is given to whoever asked in another way }
    if not Info.IsReplMode then
      Body.Add(TReturnStatement.Create(Value, TReturnType.kNormal, kNoSourcePosition));
  end;
  Processor.Free;
end;

end.
