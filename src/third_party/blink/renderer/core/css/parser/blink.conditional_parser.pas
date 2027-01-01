{ blink.conditional_parser - reads questions that are joined with not, and and
  or. After Chromium 150's
  third_party/blink/renderer/core/css/parser/conditional_parser.* Copyright
  2025 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE. }
unit blink.conditional_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_tokenizer, blink.conditional_exp_node;

type
  { what follows the name of the rule. It holds nothing: free it after use }
  TConditionalParser = class
  protected
    { what is between parentheses, if it is no condition itself. nil, wherever the stream is, if there is no such }
    function ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode; virtual; abstract;
    { the next token is that of a function. nil in the same way }
    function ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode; virtual; abstract;
  public
    { nil if it is wrong }
    function ConsumeCondition(var Stream: TCSSParserTokenStream; AllowOr: Boolean = True): TConditionalExpNode;
    function ConsumeInner(var Stream: TCSSParserTokenStream): TConditionalExpNode;
  end;

implementation

uses blink.string_view, blink.css_parsing_utils;

{ anything in parentheses, which is unknown then }
function ConsumeGeneralEnclosed(var Stream: TCSSParserTokenStream): TConditionalExpNode;
var Guard: TCSSParserTokenStream.TBlockGuard; Start: LongInt; Text: UnicodeString;
begin
  if not (Stream.Peek.GetType in [kLeftParenthesisToken, kFunctionToken]) then Exit(nil);
  Start := Stream.Offset;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  ConsumeAnyValue(Stream);
  if not Stream.AtEnd then Exit(nil);
  Guard.Leave;
  Text := Stream.StringRangeAt(Start, Stream.Offset - Start).ToString;
  Stream.ConsumeWhitespace;
  Result := TConditionalExpNode.MakeUnknown(Text);
end;

{ not a, or a and b and c, or a or b or c. It is the same for media queries, container queries and if(). }
function TConditionalParser.ConsumeCondition(var Stream: TCSSParserTokenStream; AllowOr: Boolean):
  TConditionalExpNode;
begin
  if ConsumeIfIdent(Stream, 'not') then Exit(TConditionalExpNode.MakeNot(ConsumeInner(Stream)));
  Result := ConsumeInner(Stream);
  if AtIdent(Stream.Peek^, 'and') then
  begin
    while (Result <> nil) and ConsumeIfIdent(Stream, 'and') do
      Result := TConditionalExpNode.MakeAnd(Result, ConsumeInner(Stream));
  end
  else if AllowOr then
  begin
    while (Result <> nil) and ConsumeIfIdent(Stream, 'or') do
      Result := TConditionalExpNode.MakeOr(Result, ConsumeInner(Stream));
  end;
end;

{ Something in parentheses, or a function. If neither is understood it is unknown, and not wrong: a later version of CSS
  may have it. }
function TConditionalParser.ConsumeInner(var Stream: TCSSParserTokenStream): TConditionalExpNode;
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  State: TCSSParserTokenStream.TState;
begin
  case Stream.Peek.GetType of
    kLeftParenthesisToken:
    begin
      Guard.Enter(Stream);
      Stream.ConsumeWhitespace;
      Stream.EnsureLookAhead;
      State := Stream.Save;
      { A single question comes first, and then a whole condition is tried from the same place. }
      Result := ConsumeLeaf(Stream);
      if Result = nil then
      begin
        Stream.Restore(State);
        Result := ConsumeCondition(Stream);
      end;
      if (Result <> nil) and Guard.Release then
      begin
        Guard.Leave;
        Stream.ConsumeWhitespace;
        Exit(TConditionalExpNode.MakeNested(Result));
      end;
      Guard.Leave;
    end;
    kFunctionToken:
    begin
      State := Stream.Save;
      Result := ConsumeFunction(Stream);
      if Result <> nil then
      begin
        Stream.ConsumeWhitespace;
        Exit;
      end;
      Stream.Restore(State);
    end;
  end;
  Result := ConsumeGeneralEnclosed(Stream);
end;

end.
