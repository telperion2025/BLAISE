{ blink.css_math_expression_node_parser - reads calc(), min(), round() and the
  like in a style sheet, and works out at once what can be. After the class
  CSSMathExpressionNodeParser in Chromium 150's
  third_party/blink/renderer/core/css/css_math_expression_node.cc.
  Copyright (C) 2011, 2012 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - What blink.css_primitive_value leaves out is not read here either.
  - Whether sibling-index() is allowed is one of the flags. }
unit blink.css_math_expression_node_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_tokenizer, blink.css_primitive_value;

type
  TMathParsingFlag = (kAllowPercent, kAllowCalcSize, kAllowAutoInCalcSize, kAllowContentInCalcSize,
    { it is in a rule for elements, so sibling-index() has a meaning }
    kInElementContext);
  TMathParsingFlags = set of TMathParsingFlag;

  { what r, g and b are in a colour that is made from another; without a value if that is not known yet }
  TCSSColorChannel = record
    ID: TCSSValueID;
    HasValue: Boolean;
    Value: Double;
  end;
  TCSSColorChannelMap = array of TCSSColorChannel;

{ is it calc() or one of its kind? }
function IsSupportedMathFunction(FunctionID: TCSSValueID): Boolean;
{ Stream is within the parentheses of the function, and is at their end afterwards. nil if there is an error }
function ParseMathFunction(FunctionID: TCSSValueID; var Stream: TCSSParserTokenStream; Flags: TMathParsingFlags;
  const Channels: TCSSColorChannelMap = nil): TCSSMathExpressionNode;
{ is it one that calc-size() may start from, and that width may be? }
function ValidWidthOrHeightKeyword(ID: TCSSValueID): Boolean;

implementation

uses Math, blink.css_unit_type, blink.math_functions;

type
  { what differs from place to place in a calculation }
  TState = record
    Depth: LongInt;
    AllowSizeKeyword, AllowClampNone: Boolean;
  end;

  TParser = record
    Flags: TMathParsingFlags;
    Channels: TCSSColorChannelMap;
    { WhitespaceAfter: is there any after it? + and - need it }
    function ParseValue(var Stream: TCSSParserTokenStream; const State: TState;
      out WhitespaceAfter: Boolean): TCSSMathExpressionNode;
    function ParseTerm(var Stream: TCSSParserTokenStream; const State: TState;
      out WhitespaceAfter: Boolean): TCSSMathExpressionNode;
    function ParseProduct(var Stream: TCSSParserTokenStream; const State: TState;
      out WhitespaceAfter: Boolean): TCSSMathExpressionNode;
    function ParseSum(var Stream: TCSSParserTokenStream; State: TState): TCSSMathExpressionNode;
    function ParseCalcSize(var Stream: TCSSParserTokenStream; State: TState): TCSSMathExpressionNode;
    function ParseFunction(FunctionID: TCSSValueID; var Stream: TCSSParserTokenStream;
      State: TState): TCSSMathExpressionNode;
  end;

{ The words that may be the basis of calc-size(). }
function ValidWidthOrHeightKeyword(ID: TCSSValueID): Boolean;
begin
  case ID of
    TCSSValueID.kMinContent, TCSSValueID.kMaxContent, TCSSValueID.kFitContent, TCSSValueID.kStretch,
    TCSSValueID.kWebkitMinContent, TCSSValueID.kWebkitMaxContent, TCSSValueID.kWebkitFitContent,
    TCSSValueID.kWebkitFillAvailable: Result := True;
    else Result := False;
  end;
end;

{ Which operator a function is, and how many arguments it takes. }
function ArgumentsOf(FunctionID: TCSSValueID; out Op: TCalculationOperator; out Least, Most: LongInt): Boolean;

  procedure Take(AnOp: TCalculationOperator; ALeast, AMost: LongInt);
  begin
    Op := AnOp;
    Least := ALeast;
    Most := AMost;
  end;

begin
  Result := True;
  Take(TCalculationOperator.kAdd, 1, 1);
  case FunctionID of
    TCSSValueID.kCalc, TCSSValueID.kWebkitCalc: ;
    TCSSValueID.kMin: Take(TCalculationOperator.kMin, 1, MaxInt);
    TCSSValueID.kMax: Take(TCalculationOperator.kMax, 1, MaxInt);
    TCSSValueID.kClamp: Take(TCalculationOperator.kClamp, 3, 3);
    TCSSValueID.kSin: Op := TCalculationOperator.kSin;
    TCSSValueID.kCos: Op := TCalculationOperator.kCos;
    TCSSValueID.kTan: Op := TCalculationOperator.kTan;
    TCSSValueID.kAsin: Op := TCalculationOperator.kAsin;
    TCSSValueID.kAcos: Op := TCalculationOperator.kAcos;
    TCSSValueID.kAtan: Op := TCalculationOperator.kAtan;
    TCSSValueID.kAtan2: Take(TCalculationOperator.kAtan2, 2, 2);
    TCSSValueID.kPow: Take(TCalculationOperator.kPow, 2, 2);
    TCSSValueID.kExp: Op := TCalculationOperator.kExp;
    TCSSValueID.kSqrt: Op := TCalculationOperator.kSqrt;
    TCSSValueID.kHypot: Take(TCalculationOperator.kHypot, 1, kMaxExpressionDepth);
    TCSSValueID.kLog: Take(TCalculationOperator.kLog, 1, 2);
    TCSSValueID.kRound: Take(TCalculationOperator.kRoundNearest, 1, 2);
    TCSSValueID.kMod: Take(TCalculationOperator.kMod, 2, 2);
    TCSSValueID.kRem: Take(TCalculationOperator.kRem, 2, 2);
    TCSSValueID.kAbs: Op := TCalculationOperator.kAbs;
    TCSSValueID.kSign: Op := TCalculationOperator.kSign;
    TCSSValueID.kProgress: Take(TCalculationOperator.kProgress, 3, 3);
    else Result := False;
  end;
end;

{ The first three have rules of their own. }
function IsSupportedMathFunction(FunctionID: TCSSValueID): Boolean;
var
  Op: TCalculationOperator;
  Least, Most: LongInt;
begin
  case FunctionID of
    TCSSValueID.kCalcSize, TCSSValueID.kSiblingIndex, TCSSValueID.kSiblingCount: Result := True;
    else Result := ArgumentsOf(FunctionID, Op, Least, Most);
  end;
end;

{ A number, a constant such as pi, or a word that means something in this place. }
function TParser.ParseValue(var Stream: TCSSParserTokenStream; const State: TState;
  out WhitespaceAfter: Boolean): TCSSMathExpressionNode;

  function Number(Value: Double): TCSSMathExpressionNode;
  begin
    Result := TCSSMathExpressionNumericLiteral.Create(Value, TUnitType.kNumber);
  end;

var
  Token: TCSSParserToken;
  ID: TCSSValueID;
  Channel: TCSSColorChannel;
begin
  Token := Stream.Consume^;
  WhitespaceAfter := Stream.Peek^.GetType = kWhitespaceToken;
  Stream.ConsumeWhitespace;
  if (Token.GetType in [kNumberToken, kDimensionToken]) or
    (Token.GetType = kPercentageToken) and (TMathParsingFlag.kAllowPercent in Flags) then
  begin
    if UnitCategory(Token.GetUnitType) = TCalculationResultCategory.kCalcOther then Exit(nil);
    Exit(TCSSMathExpressionNumericLiteral.Create(Token.NumericValue, Token.GetUnitType));
  end;
  ID := Token.Id;
  case ID of
    TCSSValueID.kInvalid: Exit(nil);
    TCSSValueID.kInfinity: Exit(Number(Infinity));
    TCSSValueID.kMinusInfinity: Exit(Number(NegInfinity));
    TCSSValueID.kNan: Exit(Number(NaN));
    TCSSValueID.kPi: Exit(Number(Pi));
    TCSSValueID.kE: Exit(Number(2.71828182845904523536));
    TCSSValueID.kSize:
      if State.AllowSizeKeyword then
        Exit(TCSSMathExpressionKeywordLiteral.Create(ID, TKeywordLiteralContext.kCalcSize));
    TCSSValueID.kNone:
      if State.AllowClampNone then
        Exit(TCSSMathExpressionKeywordLiteral.Create(ID, TKeywordLiteralContext.kClamp));
  end;
  for Channel in Channels do
    if Channel.ID = ID then
      if Channel.HasValue then Exit(Number(Channel.Value))
      else Exit(TCSSMathExpressionKeywordLiteral.Create(ID, TKeywordLiteralContext.kColorChannel));
  Result := nil;
end;

{ A value, something in brackets, or another function. }
function TParser.ParseTerm(var Stream: TCSSParserTokenStream; const State: TState;
  out WhitespaceAfter: Boolean): TCSSMathExpressionNode;
var
  Guard: TCSSParserTokenStream.TBlockGuard;
  FunctionID: TCSSValueID;
begin
  WhitespaceAfter := False;
  if Stream.AtEnd then Exit(nil);
  FunctionID := Stream.Peek^.FunctionId;
  if (Stream.Peek^.GetType = kLeftParenthesisToken) or (FunctionID = TCSSValueID.kCalc) then
  begin
    Guard.Enter(Stream);
    Stream.ConsumeWhitespace;
    Result := ParseSum(Stream, State);
    { none may only stand alone }
    if (Result = nil) or not Stream.AtEnd or IsClampKeywordLiteral(Result) then Exit(nil);
    Result.IsNestedCalc := True;
    Guard.Leave;
  end
  else if Stream.Peek^.GetType = kFunctionToken then
  begin
    Guard.Enter(Stream);
    Stream.ConsumeWhitespace;
    Result := ParseFunction(FunctionID, Stream, State);
    Guard.Leave;
  end
  else if Stream.Peek^.GetBlockType <> kNotBlock then Exit(nil)
  else Exit(ParseValue(Stream, State, WhitespaceAfter));
  WhitespaceAfter := Stream.Peek^.GetType = kWhitespaceToken;
  Stream.ConsumeWhitespace;
end;

{ a * b * c is a tree as deep as it is long, and so counts for the depth }
function DepthAfter(Node: TCSSMathExpressionNode; Depth, Outer: LongInt): LongInt;
begin
  if Node is TCSSMathExpressionOperation then Result := Depth + 1 else Result := Outer + 1;
end;

{ Terms with * or / between them, which bind stronger than + and -. }
function TParser.ParseProduct(var Stream: TCSSParserTokenStream; const State: TState;
  out WhitespaceAfter: Boolean): TCSSMathExpressionNode;
var
  Op: TCalculationOperator;
  Right: TCSSMathExpressionNode;
  Depth: LongInt;
begin
  Result := ParseTerm(Stream, State, WhitespaceAfter);
  if Result = nil then Exit;
  Depth := State.Depth + 1;
  while not Stream.AtEnd do
  begin
    if Stream.Peek^.IsDelimiter('*') then Op := TCalculationOperator.kMultiply
    else if Stream.Peek^.IsDelimiter('/') then Op := TCalculationOperator.kDivide
    else Break;
    Stream.ConsumeIncludingWhitespace;
    Right := ParseTerm(Stream, State, WhitespaceAfter);
    if Right = nil then Exit(nil);
    Result := TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(Result, Right, Op);
    if Result = nil then Exit;
    Depth := DepthAfter(Result, Depth, State.Depth);
    if Depth > kMaxExpressionDepth then Exit(nil);
  end;
  Result := MaybeSimplifySumOrProduct(Result, True);
end;

{ Products with + or - between them. }
function TParser.ParseSum(var Stream: TCSSParserTokenStream; State: TState): TCSSMathExpressionNode;
var
  WhitespaceAfter: Boolean;
  Op: TCalculationOperator;
  Right: TCSSMathExpressionNode;
  Depth: LongInt;
begin
  Inc(State.Depth);
  if State.Depth > kMaxExpressionDepth then Exit(nil);
  Result := ParseProduct(Stream, State, WhitespaceAfter);
  if Result = nil then Exit;
  Depth := State.Depth + 1;
  while not Stream.AtEnd do
  begin
    if Stream.Peek^.IsDelimiter('+') then Op := TCalculationOperator.kAdd
    else if Stream.Peek^.IsDelimiter('-') then Op := TCalculationOperator.kSubtract
    else Break;
    { 1px+ 2px and 1px +2px are errors }
    if not WhitespaceAfter then Exit(nil);
    Stream.Consume;
    if Stream.Peek^.GetType <> kWhitespaceToken then Exit(nil);
    Stream.ConsumeWhitespace;
    Right := ParseProduct(Stream, State, WhitespaceAfter);
    if Right = nil then Exit(nil);
    Result := TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(Result, Right, Op);
    if Result = nil then Exit;
    Depth := DepthAfter(Result, Depth, State.Depth);
    if Depth > kMaxExpressionDepth then Exit(nil);
  end;
  Result := MaybeSimplifySumOrProduct(Result, False);
end;

{ calc-size(auto, size * 2) }
function TParser.ParseCalcSize(var Stream: TCSSParserTokenStream; State: TState): TCSSMathExpressionNode;
var
  Basis: TCSSMathExpressionNode;
  ID: TCSSValueID;
begin
  if not (TMathParsingFlag.kAllowCalcSize in Flags) then Exit(nil);
  Stream.ConsumeWhitespace;
  ID := Stream.Peek^.Id;
  if (ID = TCSSValueID.kAny) or
    (ID = TCSSValueID.kAuto) and (TMathParsingFlag.kAllowAutoInCalcSize in Flags) or
    (ID = TCSSValueID.kContent) and (TMathParsingFlag.kAllowContentInCalcSize in Flags) or
    ValidWidthOrHeightKeyword(ID) then
  begin
    { flex-basis, which takes content, does not take the old names }
    if TMathParsingFlag.kAllowContentInCalcSize in Flags then
      case ID of
        TCSSValueID.kWebkitMinContent, TCSSValueID.kWebkitMaxContent, TCSSValueID.kWebkitFitContent,
        TCSSValueID.kWebkitFillAvailable: Exit(nil);
      end;
    Stream.ConsumeIncludingWhitespace;
    Basis := TCSSMathExpressionKeywordLiteral.Create(ID, TKeywordLiteralContext.kCalcSize);
  end
  else Basis := ParseSum(Stream, State);
  if (Basis = nil) or not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  State.AllowSizeKeyword := ID <> TCSSValueID.kAny;
  Result := ParseSum(Stream, State);
  if Result <> nil then Result := TCSSMathExpressionOperation.CreateCalcSizeOperation(Basis, Result);
end;

{ What is between the brackets of a function, separated by commas; then the node for it. }
function TParser.ParseFunction(FunctionID: TCSSValueID; var Stream: TCSSParserTokenStream;
  State: TState): TCSSMathExpressionNode;
var
  Op: TCalculationOperator;
  Least, Most: LongInt;
  Nodes: TCSSMathExpressionNodes;
  HasStrategy: Boolean;
begin
  State.AllowClampNone := False;
  case FunctionID of
    TCSSValueID.kCalcSize: Exit(ParseCalcSize(Stream, State));
    TCSSValueID.kSiblingIndex, TCSSValueID.kSiblingCount:
    begin
      if not (TMathParsingFlag.kInElementContext in Flags) or not Stream.AtEnd then Exit(nil);
      Exit(TCSSMathExpressionSiblingFunction.Create(FunctionID));
    end;
  end;
  if not ArgumentsOf(FunctionID, Op, Least, Most) then Exit(nil);
  State.AllowClampNone := FunctionID = TCSSValueID.kClamp;
  { round(up, 5.3px, 1px): the way of rounding comes first and may be left out. }
  if FunctionID = TCSSValueID.kRound then
  begin
    HasStrategy := True;
    case Stream.Peek^.Id of
      TCSSValueID.kNearest: ;
      TCSSValueID.kUp: Op := TCalculationOperator.kRoundUp;
      TCSSValueID.kDown: Op := TCalculationOperator.kRoundDown;
      TCSSValueID.kToZero: Op := TCalculationOperator.kRoundToZero;
      else HasStrategy := False;
    end;
    if HasStrategy then
    begin
      Stream.ConsumeIncludingWhitespace;
      if not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
    end;
  end;
  Nodes := nil;
  while not Stream.AtEnd and (Length(Nodes) < Most) do
  begin
    if (Nodes <> nil) and not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
    Stream.ConsumeWhitespace;
    Result := ParseSum(Stream, State);
    if Result = nil then Exit;
    SetLength(Nodes, Length(Nodes) + 1);
    Nodes[High(Nodes)] := Result;
  end;
  if not Stream.AtEnd or (Length(Nodes) < Least) then Exit(nil);
  Result := nil;
  case Op of
    { calc() itself }
    TCalculationOperator.kAdd: if not Nodes[0].IsCalcSize then Result := Nodes[0];
    TCalculationOperator.kMin..TCalculationOperator.kClamp:
      Result := TCSSMathExpressionOperation.CreateComparisonFunction(Nodes, Op);
    TCalculationOperator.kSin..TCalculationOperator.kAtan2:
      Result := TCSSMathExpressionOperation.CreateTrigonometricFunction(Nodes, Op);
    TCalculationOperator.kPow, TCalculationOperator.kLog..TCalculationOperator.kHypot:
      Result := TCSSMathExpressionOperation.CreateExponentialFunction(Nodes, Op);
    TCalculationOperator.kRoundNearest..TCalculationOperator.kRem:
    begin
      if Length(Nodes) = 1 then
      begin
        { only a number is rounded to 1 without saying so }
        if Nodes[0].Category <> TCalculationResultCategory.kCalcNumber then Exit(nil);
        SetLength(Nodes, 2);
        Nodes[1] := TCSSMathExpressionNumericLiteral.Create(1, TUnitType.kNumber);
      end;
      Result := TCSSMathExpressionOperation.CreateSteppedValueFunction(Nodes, Op);
    end;
    TCalculationOperator.kAbs, TCalculationOperator.kSign:
      Result := TCSSMathExpressionOperation.CreateSignRelatedFunction(Nodes[0], Op);
    TCalculationOperator.kProgress: Result := TCSSMathExpressionOperation.CreateProgressFunction(Nodes);
  end;
end;

function ParseMathFunction(FunctionID: TCSSValueID; var Stream: TCSSParserTokenStream; Flags: TMathParsingFlags;
  const Channels: TCSSColorChannelMap): TCSSMathExpressionNode;
var Parser: TParser;
begin
  Parser.Flags := Flags;
  Parser.Channels := Channels;
  Result := Parser.ParseFunction(FunctionID, Stream, Default(TState));
end;

end.
