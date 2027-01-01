{ v8.ast_traversal_visitor - goes through all of a syntax tree. After Chromium 150's
  v8/src/ast/ast-traversal-visitor.h. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: there is one method for all nodes, not one for each kind. }
unit v8.ast_traversal_visitor;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.zone;

type
  { to be used by those who look for something in all of a tree }
  TAstTraversalVisitor = class
  private
    FHasStackOverflow: Boolean;
    FStackLimit: PtrUInt;
  protected
    { what is within Node }
    procedure VisitChildren(Node: TAstNode); virtual;
    procedure VisitDeclarations(const List: TZoneList<TDeclaration>);
    procedure VisitStatements(const List: TStatementList);
    procedure VisitExpressions(const List: TExpressionList);
    { a key is only visited if it has to be computed }
    procedure VisitClassProperty(ClassProperty: TClassLiteralProperty);
  public
    { StackLimit is the lowest address that the stack may reach }
    constructor Create(AStackLimit: PtrUInt);
    { nil has nothing in it }
    procedure Visit(Node: TAstNode); virtual;
    property HasStackOverflow: Boolean read FHasStackOverflow;
  end;

implementation

constructor TAstTraversalVisitor.Create(AStackLimit: PtrUInt);
begin
  inherited Create;
  FStackLimit := AStackLimit;
end;

{ stops for good once the stack is nearly full }
procedure TAstTraversalVisitor.Visit(Node: TAstNode);
var
  Here: Byte;
begin
  if (Node = nil) or FHasStackOverflow then
    Exit;
  { the address of a variable here says how deep it went }
  if PtrUInt(@Here) < FStackLimit then
  begin
    FHasStackOverflow := True;
    Exit;
  end;
  VisitChildren(Node);
end;

procedure TAstTraversalVisitor.VisitDeclarations(const List: TZoneList<TDeclaration>);
var
  I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    Visit(List[I]);
end;

procedure TAstTraversalVisitor.VisitStatements(const List: TStatementList);
var
  I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    Visit(List[I]);
end;

procedure TAstTraversalVisitor.VisitExpressions(const List: TExpressionList);
var
  I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    Visit(List[I]);
end;

{ a name that is written down is no part of the program }
procedure TAstTraversalVisitor.VisitClassProperty(ClassProperty: TClassLiteralProperty);
begin
  if not ClassProperty.Key.IsLiteral then
    Visit(ClassProperty.Key);
  Visit(ClassProperty.Value);
end;

{ the order is the one of the script }
procedure TAstTraversalVisitor.VisitChildren(Node: TAstNode);
var
  I: LongInt;
begin
  case Node.NodeType of
    { the variable of a declaration is no child }
    TNodeType.kFunctionDeclaration:
      Visit(TFunctionDeclaration(Node).FunctionLiteral);
    TNodeType.kBlock:
      begin
        if TBlock(Node).Scope <> nil then
          VisitDeclarations(TBlock(Node).Scope.Declarations);
        VisitStatements(TBlock(Node).Statements);
      end;
    TNodeType.kExpressionStatement:
      Visit(TExpressionStatement(Node).Expression);
    TNodeType.kSloppyBlockFunctionStatement:
      { the function itself is visited with the declarations }
      Visit(TSloppyBlockFunctionStatement(Node).Statement);
    TNodeType.kIfStatement:
      begin
        Visit(TIfStatement(Node).Condition);
        Visit(TIfStatement(Node).ThenStatement);
        Visit(TIfStatement(Node).ElseStatement);
      end;
    TNodeType.kReturnStatement:
      Visit(TReturnStatement(Node).Expression);
    TNodeType.kWithStatement:
      begin
        Visit(TWithStatement(Node).Expression);
        Visit(TWithStatement(Node).Statement);
      end;
    TNodeType.kSwitchStatement:
      begin
        Visit(TSwitchStatement(Node).Tag);
        for I := 0 to TSwitchStatement(Node).Cases.Count - 1 do
        begin
          Visit(TSwitchStatement(Node).Cases[I].CaseLabel);
          VisitStatements(TSwitchStatement(Node).Cases[I].Statements);
        end;
      end;
    TNodeType.kDoWhileStatement:
      begin
        { the body comes first here }
        Visit(TDoWhileStatement(Node).Body);
        Visit(TDoWhileStatement(Node).Condition);
      end;
    TNodeType.kWhileStatement:
      begin
        Visit(TWhileStatement(Node).Condition);
        Visit(TWhileStatement(Node).Body);
      end;
    TNodeType.kForStatement:
      begin
        Visit(TForStatement(Node).Init);
        Visit(TForStatement(Node).Condition);
        Visit(TForStatement(Node).Next);
        Visit(TForStatement(Node).Body);
      end;
    TNodeType.kForInStatement, TNodeType.kForOfStatement:
      begin
        Visit(TForEachStatement(Node).Each);
        Visit(TForEachStatement(Node).Subject);
        Visit(TForEachStatement(Node).Body);
      end;
    TNodeType.kTryCatchStatement:
      begin
        Visit(TTryCatchStatement(Node).TryBlock);
        Visit(TTryCatchStatement(Node).CatchBlock);
      end;
    TNodeType.kTryFinallyStatement:
      begin
        Visit(TTryFinallyStatement(Node).TryBlock);
        Visit(TTryFinallyStatement(Node).FinallyBlock);
      end;
    TNodeType.kInitializeClassMembersStatement:
      for I := 0 to TInitializeClassMembersStatement(Node).Fields.Count - 1 do
        VisitClassProperty(TInitializeClassMembersStatement(Node).Fields[I]);
    TNodeType.kInitializeClassStaticElementsStatement:
      for I := 0 to TInitializeClassStaticElementsStatement(Node).Elements.Count - 1 do
        { each element is either a field or a block }
        with TInitializeClassStaticElementsStatement(Node).Elements[I] do
          if ClassProperty <> nil then
            VisitClassProperty(ClassProperty)
          else
            Visit(StaticBlock);
    TNodeType.kFunctionLiteral:
      begin
        VisitDeclarations(TFunctionLiteral(Node).Scope.Declarations);
        VisitStatements(TFunctionLiteral(Node).Body);
      end;
    TNodeType.kConditionalChain:
      begin
        for I := 0 to TConditionalChain(Node).Entries.Count - 1 do
        begin
          Visit(TConditionalChain(Node).Entries[I].Condition);
          Visit(TConditionalChain(Node).Entries[I].ThenExpression);
        end;
        Visit(TConditionalChain(Node).ElseExpression);
      end;
    TNodeType.kConditional:
      begin
        Visit(TConditional(Node).Condition);
        Visit(TConditional(Node).ThenExpression);
        Visit(TConditional(Node).ElseExpression);
      end;
    TNodeType.kObjectLiteral:
      for I := 0 to TObjectLiteral(Node).Properties.Count - 1 do
      begin
        Visit(TObjectLiteral(Node).Properties[I].Key);
        Visit(TObjectLiteral(Node).Properties[I].Value);
      end;
    TNodeType.kArrayLiteral:
      VisitExpressions(TArrayLiteral(Node).Values);
    TNodeType.kAssignment, TNodeType.kCompoundAssignment:
      begin
        Visit(TAssignment(Node).Target);
        Visit(TAssignment(Node).Value);
      end;
    TNodeType.kYield, TNodeType.kYieldStar, TNodeType.kAwait:
      Visit(TSuspend(Node).Expression);
    TNodeType.kThrow:
      Visit(TThrow(Node).Exception);
    TNodeType.kOptionalChain:
      Visit(TOptionalChain(Node).Expression);
    TNodeType.kProperty:
      begin
        Visit(TProperty(Node).Obj);
        Visit(TProperty(Node).Key);
      end;
    TNodeType.kCall, TNodeType.kCallNew:
      begin
        Visit(TCallBase(Node).Expression);
        VisitExpressions(TCallBase(Node).Arguments);
      end;
    TNodeType.kCallRuntime:
      VisitExpressions(TCallRuntime(Node).Arguments);
    TNodeType.kUnaryOperation:
      Visit(TUnaryOperation(Node).Expression);
    TNodeType.kCountOperation:
      Visit(TCountOperation(Node).Expression);
    TNodeType.kBinaryOperation:
      begin
        Visit(TBinaryOperation(Node).Left);
        Visit(TBinaryOperation(Node).Right);
      end;
    TNodeType.kNaryOperation:
      begin
        Visit(TNaryOperation(Node).First);
        for I := 0 to TNaryOperation(Node).Subsequent.Count - 1 do
          Visit(TNaryOperation(Node).Subsequent[I].Expression);
      end;
    TNodeType.kCompareOperation:
      begin
        Visit(TCompareOperation(Node).Left);
        Visit(TCompareOperation(Node).Right);
      end;
    TNodeType.kClassLiteral:
      begin
        Visit(TClassLiteral(Node).Extends);
        Visit(TClassLiteral(Node).ConstructorFunction);
        Visit(TClassLiteral(Node).StaticInitializer);
        Visit(TClassLiteral(Node).InstanceMembersInitializerFunction);
        for I := 0 to TClassLiteral(Node).PrivateMembers.Count - 1 do
          Visit(TClassLiteral(Node).PrivateMembers[I].Value);
        for I := 0 to TClassLiteral(Node).PublicMembers.Count - 1 do
          VisitClassProperty(TClassLiteral(Node).PublicMembers[I]);
      end;
    TNodeType.kSpread:
      Visit(TSpread(Node).Expression);
    { there are only strings in it }
    TNodeType.kGetTemplateObject, TNodeType.kEmptyParentheses:
      ;
    TNodeType.kTemplateLiteral:
      VisitExpressions(TTemplateLiteral(Node).Substitutions);
    TNodeType.kImportCallExpression:
      begin
        Visit(TImportCallExpression(Node).Specifier);
        Visit(TImportCallExpression(Node).ImportOptions);
      end;
    TNodeType.kSuperPropertyReference:
      Visit(TSuperPropertyReference(Node).HomeObject);
    TNodeType.kSuperCallReference:
      begin
        Visit(TSuperCallReference(Node).NewTargetVariable);
        Visit(TSuperCallReference(Node).ThisFunctionVariable);
      end;
    TNodeType.kSuperCallForwardArgs:
      Visit(TSuperCallForwardArgs(Node).Expression);
  end;
end;

end.
