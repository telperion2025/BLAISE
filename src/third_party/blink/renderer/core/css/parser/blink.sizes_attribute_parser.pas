{ blink.sizes_attribute_parser - how wide a picture will be, as sizes="(min-width: 500px) 50vw, 100vw" says. After
  Chromium 150's third_party/blink/renderer/core/css/parser/sizes_attribute_parser.*. Copyright 2014 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Calculations are those of all CSS: all of its functions can be in one.
  - auto is as if there was nothing: how wide the box is is not known yet. }
unit blink.sizes_attribute_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_parser_context, blink.media_query_evaluator;

{ in pixels. As wide as the window if the attribute is wrong, or says nothing }
function SizeOfSizesAttribute(const Text: UnicodeString; Context: TCSSParserContext; Evaluator: TMediaQueryEvaluator):
  Single;

implementation

uses
  Math, blink.css_tokenizer, blink.css_value_keywords, blink.css_primitive_value, blink.css_parsing_utils,
  blink.media_query, blink.media_query_parser;

{ sizes="(max-width: 600px) 100vw, 50vw": the first entry whose condition is true gives the width at which a picture
  will be shown. The pictures of srcset are chosen by it before there is any layout. Without a good entry it is the
  width of the window. }
function SizeOfSizesAttribute(const Text: UnicodeString; Context: TCSSParserContext; Evaluator: TMediaQueryEvaluator):
  Single;
var
  Stream: TCSSParserTokenStream;
  Start: TCSSParserTokenStream.TState;
  Value: TCSSPrimitiveValue;
  Size: Double;
begin
  Stream.Init(Text);
  while not Stream.AtEnd do
  begin
    Stream.ConsumeWhitespace;
    if AtIdent(Stream.Peek^, 'auto') then
      Break;
    Start := Stream.Save;
    { An entry without a condition fits always. Then what was read is not a condition, and is read again as a length. }
    if not Evaluator.Eval(TMediaQueryParser.ParseMediaCondition(Stream)) then
    begin
      Stream.EnsureLookAhead;
      Stream.Restore(Start);
    end;
    if Stream.Peek.GetType <> kCommaToken then
    begin
      Value := ConsumeLength(Stream, Context, TCSSValueRange.kNonNegative);
      if Value <> nil then
      begin
        Size := Value.ComputeLength(Evaluator.MediaValues);
        Stream.ConsumeWhitespace;
        if (Stream.AtEnd or (Stream.Peek.GetType = kCommaToken)) and not IsNan(Size) and not IsInfinite(Size) then
          Exit(EnsureRange(Size, 0, MaxSingle));
      end;
    end;
    Stream.SkipUntilPeekedTypeIs([kCommaToken]);
    if not Stream.AtEnd then
      Stream.Consume;
  end;
  Result := Evaluator.MediaValues.Data.ViewportWidth;
end;

end.
