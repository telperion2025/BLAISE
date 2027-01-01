{ blink.container_query - what a @container rule asks, and of which container.
  After Chromium 150's third_party/blink/renderer/core/css/container_query.*,
  container_query_set.* and container_selector.*, and what reads it of
  css/parser/container_query_parser.* Copyright 2021-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - What kind of container a question needs is found when it is answered. }
unit blink.container_query;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.atomic_string, blink.css_tokenizer, blink.css_parser_context, blink.conditional_exp_node;

type
  TContainerQuery = class(TGarbageCollected)
  private
    FName: TAtomicString;
    FQuery: TConditionalExpNode;
  public
    { Name may be empty, for any container, or Query nil, for one that needs only be there }
    constructor Create(const Name: TAtomicString; Query: TConditionalExpNode);
    procedure Trace(Visitor: TVisitor); override;
    function ToString: UnicodeString; reintroduce;
    property Name: TAtomicString read FName;
    property Query: TConditionalExpNode read FQuery;
  end;

  TContainerQueries = array of TContainerQuery;

{ those with commas between them, up to what is none. nil if it is wrong }
function ParseContainerQuerySet(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TContainerQueries;
function ContainerQueriesText(const Queries: TContainerQueries): UnicodeString;

implementation

uses blink.string_view, blink.css_value_keywords, blink.css_value, blink.css_markup, blink.css_parsing_utils,
  blink.media_query_parser;

type
  Kw = TCSSValueID;

{ Query is nil if only a container of this name is asked for. }
constructor TContainerQuery.Create(const Name: TAtomicString; Query: TConditionalExpNode);
begin
  FName := Name;
  FQuery := Query;
end;

procedure TContainerQuery.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FQuery);
end;

function TContainerQuery.ToString: UnicodeString;
begin
  Result := '';
  if not FName.IsEmpty then
  begin
    SerializeIdentifier(UnicodeString(FName), Result);
    if FQuery <> nil then Result := Result + ' ';
  end;
  if FQuery <> nil then Result := Result + FQuery.Serialize;
end;

{ https://drafts.csswg.org/css-conditional-5/#container-rule. Nil if it is not understood. }
function ParseContainerQuerySet(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TContainerQueries;
var
  Ident: TCSSCustomIdentValue;
  Name: TAtomicString;
  Query: TConditionalExpNode;
begin
  Result := nil;
  repeat
    Name := TAtomicString.Create('');
    Ident := nil;
    if not (AtIdent(Stream.Peek^, 'not') or AtIdent(Stream.Peek^, 'and') or AtIdent(Stream.Peek^, 'or')) then
      Ident := TCSSCustomIdentValue(ConsumeCustomIdent(Stream, [Kw.kNone]));
    if Ident <> nil then Name := Ident.Value;
    Query := TContainerQueryParser.ParseCondition(Stream);
    if (Query = nil) and (Ident = nil) then Exit(nil);
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := TContainerQuery.Create(Name, Query);
    Stream.ConsumeWhitespace;
  until not ConsumeCommaIncludingWhitespace(Stream) or Stream.AtEnd;
end;

function ContainerQueriesText(const Queries: TContainerQueries): UnicodeString;
var I: SizeInt;
begin
  Result := '';
  for I := 0 to High(Queries) do
  begin
    if I > 0 then Result := Result + ', ';
    Result := Result + Queries[I].ToString;
  end;
end;

end.
