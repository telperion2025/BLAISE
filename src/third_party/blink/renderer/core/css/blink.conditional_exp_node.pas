{ blink.conditional_exp_node - what @media, @container and their like ask, as a
  tree of questions joined with not, and and or. After Chromium 150's
  third_party/blink/renderer/core/css/conditional_exp_node.* and
  kleene_value.h. Copyright 2025 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Questions about navigation and media queries within a condition are not
    here, as nothing in this version asks them. }
unit blink.conditional_exp_node;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap;

type
  { in this order: the lesser of two is that of both, the greater that of one of them }
  TKleeneValue = (kFalse, kUnknown, kTrue);

  TConditionalExpNode = class;

  { answers the questions }
  TConditionalExpNodeVisitor = class
  public
    { Node is one that asks something: for a media query a TMediaQueryFeatureExpNode }
    function EvaluateFeature(Node: TConditionalExpNode): TKleeneValue; virtual;
    { before what is in the parentheses }
    procedure EnterFunction(const Name: UnicodeString); virtual;
  end;

  TConditionalExpNode = class(TGarbageCollected)
  public
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; virtual; abstract;
    function Serialize: UnicodeString; virtual; abstract;
    { These are nil if an operand is nil }
    class function MakeNot(Operand: TConditionalExpNode): TConditionalExpNode; static;
    class function MakeNested(Operand: TConditionalExpNode): TConditionalExpNode; static;
    class function MakeFunction(Operand: TConditionalExpNode; const Name: UnicodeString): TConditionalExpNode; static;
    class function MakeAnd(Left, Right: TConditionalExpNode): TConditionalExpNode; static;
    class function MakeOr(Left, Right: TConditionalExpNode): TConditionalExpNode; static;
    { something in parentheses that a later version may know }
    class function MakeUnknown(const Text: UnicodeString): TConditionalExpNode; static;
  end;

function KleeneNot(A: TKleeneValue): TKleeneValue;
function KleeneAnd(A, B: TKleeneValue): TKleeneValue;
function KleeneOr(A, B: TKleeneValue): TKleeneValue;

implementation

type
  TUnaryNode = class(TConditionalExpNode)
  protected
    FOperand: TConditionalExpNode;
  public
    constructor Create(Operand: TConditionalExpNode);
    procedure Trace(Visitor: TVisitor); override;
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
  end;

  TNotNode = class(TUnaryNode)
  public
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
  end;

  TNestedNode = class(TUnaryNode)
  public
    function Serialize: UnicodeString; override;
  end;

  TFunctionNode = class(TUnaryNode)
  private
    FName: UnicodeString;
  public
    constructor Create(Operand: TConditionalExpNode; const Name: UnicodeString);
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
  end;

  TCompoundNode = class(TConditionalExpNode)
  protected
    FLeft, FRight: TConditionalExpNode;
  public
    constructor Create(Left, Right: TConditionalExpNode);
    procedure Trace(Visitor: TVisitor); override;
  end;

  TAndNode = class(TCompoundNode)
  public
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
  end;

  TOrNode = class(TCompoundNode)
  public
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
  end;

  TUnknownNode = class(TConditionalExpNode)
  private
    FText: UnicodeString;
  public
    constructor Create(const Text: UnicodeString);
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
  end;

{ The three values are in the order false, unknown, true, so that these are the opposite, the smallest and the largest.
  }
function KleeneNot(A: TKleeneValue): TKleeneValue;
begin
  Result := TKleeneValue(Ord(High(TKleeneValue)) - Ord(A));
end;

function KleeneAnd(A, B: TKleeneValue): TKleeneValue;
begin
  if A < B then Result := A else Result := B;
end;

function KleeneOr(A, B: TKleeneValue): TKleeneValue;
begin
  if A > B then Result := A else Result := B;
end;

{ --- TConditionalExpNodeVisitor --- }

{ Those that know something about the feature have their own. }
function TConditionalExpNodeVisitor.EvaluateFeature(Node: TConditionalExpNode): TKleeneValue;
begin
  Result := TKleeneValue.kUnknown;
end;

procedure TConditionalExpNodeVisitor.EnterFunction(const Name: UnicodeString);
begin
end;

{ --- TConditionalExpNode --- }

{ All of these pass on nil, so that the parser needs to look only at the end. }
class function TConditionalExpNode.MakeNot(Operand: TConditionalExpNode): TConditionalExpNode;
begin
  if Operand = nil then Result := nil else Result := TNotNode.Create(Operand);
end;

class function TConditionalExpNode.MakeNested(Operand: TConditionalExpNode): TConditionalExpNode;
begin
  if Operand = nil then Result := nil else Result := TNestedNode.Create(Operand);
end;

class function TConditionalExpNode.MakeFunction(Operand: TConditionalExpNode; const Name: UnicodeString):
  TConditionalExpNode;
begin
  if Operand = nil then Result := nil else Result := TFunctionNode.Create(Operand, Name);
end;

class function TConditionalExpNode.MakeAnd(Left, Right: TConditionalExpNode): TConditionalExpNode;
begin
  if (Left = nil) or (Right = nil) then Result := nil else Result := TAndNode.Create(Left, Right);
end;

class function TConditionalExpNode.MakeOr(Left, Right: TConditionalExpNode): TConditionalExpNode;
begin
  if (Left = nil) or (Right = nil) then Result := nil else Result := TOrNode.Create(Left, Right);
end;

class function TConditionalExpNode.MakeUnknown(const Text: UnicodeString): TConditionalExpNode;
begin
  Result := TUnknownNode.Create(Text);
end;

{ --- the nodes --- }

constructor TUnaryNode.Create(Operand: TConditionalExpNode);
begin
  FOperand := Operand;
end;

procedure TUnaryNode.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FOperand);
end;

function TUnaryNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := FOperand.Evaluate(Visitor);
end;

function TNotNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := KleeneNot(FOperand.Evaluate(Visitor));
end;

function TNotNode.Serialize: UnicodeString;
begin
  Result := 'not ' + FOperand.Serialize;
end;

function TNestedNode.Serialize: UnicodeString;
begin
  Result := '(' + FOperand.Serialize + ')';
end;

constructor TFunctionNode.Create(Operand: TConditionalExpNode; const Name: UnicodeString);
begin
  inherited Create(Operand);
  FName := Name;
end;

{ The visitor may treat what is within style() differently from what is outside of it. }
function TFunctionNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Visitor.EnterFunction(FName);
  Result := inherited Evaluate(Visitor);
end;

function TFunctionNode.Serialize: UnicodeString;
begin
  Result := FName + '(' + FOperand.Serialize + ')';
end;

constructor TCompoundNode.Create(Left, Right: TConditionalExpNode);
begin
  FLeft := Left;
  FRight := Right;
end;

procedure TCompoundNode.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FLeft);
  Visitor.Trace(FRight);
end;

{ Asks the second only if the first leaves the answer open. }
function TAndNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := FLeft.Evaluate(Visitor);
  if Result <> TKleeneValue.kFalse then Result := KleeneAnd(Result, FRight.Evaluate(Visitor));
end;

function TAndNode.Serialize: UnicodeString;
begin
  Result := FLeft.Serialize + ' and ' + FRight.Serialize;
end;

function TOrNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := FLeft.Evaluate(Visitor);
  if Result <> TKleeneValue.kTrue then Result := KleeneOr(Result, FRight.Evaluate(Visitor));
end;

function TOrNode.Serialize: UnicodeString;
begin
  Result := FLeft.Serialize + ' or ' + FRight.Serialize;
end;

constructor TUnknownNode.Create(const Text: UnicodeString);
begin
  FText := Text;
end;

{ Something that a future browser may understand. It is kept as text. }
function TUnknownNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := TKleeneValue.kUnknown;
end;

function TUnknownNode.Serialize: UnicodeString;
begin
  Result := FText;
end;

end.
