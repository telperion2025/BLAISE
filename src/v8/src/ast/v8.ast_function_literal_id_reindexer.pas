{ v8.ast_function_literal_id_reindexer - gives other numbers to the functions within an expression. Those in the
  parameters of an arrow function are parsed before it is known that there is one, whose number comes before theirs.
  After Chromium 150's v8/src/ast/ast-function-literal-id-reindexer.*. Copyright 2017 the V8 project authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt. }
unit v8.ast_function_literal_id_reindexer;

{$mode delphi}{$H+}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.ast_traversal_visitor;

type
  TAstFunctionLiteralIdReindexer = class(TAstTraversalVisitor)
  private
    FDelta: LongInt;
  protected
    procedure VisitChildren(Node: TAstNode); override;
  public
    constructor Create(AStackLimit: PtrUInt; Delta: LongInt);
  end;

implementation

constructor TAstFunctionLiteralIdReindexer.Create(AStackLimit: PtrUInt; Delta: LongInt);
begin
  inherited Create(AStackLimit);
  FDelta := Delta;
end;

procedure TAstFunctionLiteralIdReindexer.VisitChildren(Node: TAstNode);
var
  Literal: TClassLiteral;
  I: LongInt;
begin
  if Node.NodeType <> TNodeType.kClassLiteral then
  begin
    inherited VisitChildren(Node);
    if Node.NodeType = TNodeType.kFunctionLiteral then
      TFunctionLiteral(Node).FunctionLiteralId := TFunctionLiteral(Node).FunctionLiteralId + FDelta
    else if (Node.NodeType = TNodeType.kCall) and TCall(Node).IsPossiblyEval then
      TCall(Node).EvalScopeInfoIndex := TCall(Node).EvalScopeInfoIndex + FDelta;
    Exit;
  end;
  { fields are in the functions that give them their values, too, and must be visited only once }
  Literal := TClassLiteral(Node);
  Visit(Literal.Extends);
  Visit(Literal.ConstructorFunction);
  Visit(Literal.StaticInitializer);
  Visit(Literal.InstanceMembersInitializerFunction);
  for I := 0 to Literal.PrivateMembers.Count - 1 do
    if Literal.PrivateMembers[I].Kind <> TClassLiteralPropertyKind.FIELD then
      Visit(Literal.PrivateMembers[I].Value);
  for I := 0 to Literal.PublicMembers.Count - 1 do
    if not Literal.PublicMembers[I].IsComputedName or
      (Literal.PublicMembers[I].Kind <> TClassLiteralPropertyKind.FIELD) then
      VisitClassProperty(Literal.PublicMembers[I]);
end;

end.
