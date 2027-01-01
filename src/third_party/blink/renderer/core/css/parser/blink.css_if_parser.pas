{ blink.css_if_parser - reads the conditions of if(), such as style(--a: 1) or
  media(print). After Chromium 150's
  third_party/blink/renderer/core/css/parser/css_if_parser.* and
  css/if_condition.*. Copyright 2024-2025 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - navigation() is not there: it is off in Chromium 150. }
unit blink.css_if_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.css_tokenizer, blink.css_parser_context, blink.conditional_exp_node, blink.conditional_parser;

type
  { asks the visitor by EvaluateFeature, as style() does }
  TIfTestMedia = class(TConditionalExpNode)
  private
    FQuery: TConditionalExpNode;
  public
    constructor Create(Query: TConditionalExpNode);
    procedure Trace(Visitor: TVisitor); override;
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
    property Query: TConditionalExpNode read FQuery;
  end;

  { what is known already: supports() and else }
  TIfConstant = class(TConditionalExpNode)
  private
    FValue: Boolean;
  public
    constructor Create(Value: Boolean);
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
  end;

  TCSSIfParser = class(TConditionalParser)
  private
    FContext: TCSSParserContext;
  protected
    function ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
    function ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
  public
    constructor Create(Context: TCSSParserContext);
    { up to the colon. nil if it is wrong }
    function ConsumeIfCondition(var Stream: TCSSParserTokenStream): TConditionalExpNode;
  end;

implementation

uses blink.css_value_keywords, blink.css_parser, blink.media_query_parser;

constructor TIfTestMedia.Create(Query: TConditionalExpNode);
begin
  inherited Create;
  FQuery := Query;
end;

procedure TIfTestMedia.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FQuery);
end;

{ The queries of a page and those of if() are answered by the same visitor, which has to tell them apart. }
function TIfTestMedia.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := Visitor.EvaluateFeature(Self);
end;

function TIfTestMedia.Serialize: UnicodeString;
begin
  Result := 'media(' + FQuery.Serialize + ')';
end;

constructor TIfConstant.Create(Value: Boolean);
begin
  inherited Create;
  FValue := Value;
end;

{ supports() is known when it is read, and else is always true. }
function TIfConstant.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  if FValue then Result := TKleeneValue.kTrue else Result := TKleeneValue.kFalse;
end;

function TIfConstant.Serialize: UnicodeString;
begin
  if FValue then Result := 'else' else Result := 'not else';
end;

{ --- TCSSIfParser }

constructor TCSSIfParser.Create(Context: TCSSParserContext);
begin
  FContext := Context;
end;

{ In parentheses alone there can only be another condition. }
function TCSSIfParser.ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  Result := nil;
end;

{ The three things that if() can ask about: style(), supports() and media(). }
function TCSSIfParser.ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode;
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  State: TCSSParserTokenStream.TState;
  Media: TMediaQueryParser;
  IsSupported: Boolean;
begin
  Result := nil;
  case Stream.Peek.FunctionId of
    TCSSValueID.kStyle: Result := TContainerQueryParser.ParseStyleFunction(Stream);
    TCSSValueID.kSupports:
      begin
        Guard.Enter(Stream);
        Stream.ConsumeWhitespace;
        if ConsumeSupportsTest(Stream, FContext, IsSupported) and Guard.Release then
          Result := TIfConstant.Create(IsSupported);
        Guard.Leave;
      end;
    TCSSValueID.kMedia:
      begin
        Guard.Enter(Stream);
        Stream.ConsumeWhitespace;
        Stream.EnsureLookAhead;
        State := Stream.Save;
        Media := TMediaQueryParser.Create;
        try
          { With parentheses around each question, or else a single one without them. }
          Result := Media.ConsumeCondition(Stream);
          if Result = nil then
          begin
            Stream.EnsureLookAhead;
            Stream.Restore(State);
            Result := Media.ConsumeFeature(Stream, TFeaturePlace.kMedia);
          end;
        finally
          Media.Free;
        end;
        if Result <> nil then
        begin
          Guard.Release;
          Result := TIfTestMedia.Create(Result);
        end;
        Guard.Leave;
      end;
  end;
end;

{ What comes before the colon in if(condition: value; else: value). }
function TCSSIfParser.ConsumeIfCondition(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  if Stream.Peek.Id = TCSSValueID.kElse then
  begin
    Stream.ConsumeIncludingWhitespace;
    Exit(TIfConstant.Create(True));
  end;
  Result := ConsumeCondition(Stream);
end;

end.
