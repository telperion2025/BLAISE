{ css_if_parser_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/parser/css_if_parser_test.cc. Copyright 2025 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit css_if_parser_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.css_parser_mode, blink.css_parser_context, blink.css_tokenizer, blink.css_if_parser;

{ can it be read as the condition of an if()? }
function ParseQuery(const Text: UnicodeString): Boolean;
var
  Stream: TCSSParserTokenStream;
  Parser: TCSSIfParser;
begin
  Stream.Init(Text);
  Parser := TCSSIfParser.Create(TCSSParserContext.Create(kHTMLStandardMode, True));
  try
    Result := Parser.ConsumeIfCondition(Stream) <> nil;
  finally
    Parser.Free;
  end;
end;

{ questions about the style, the window and what the browser can do, with and,
  or and not }
procedure CSSIfParserTest_ConsumeValidCondition;
const
  kTests: array[0..30] of UnicodeString = (
    'style(--x)',
    'style(((--x)))',
    'style((--x) and (--y: 10))',
    'style((--x) and ((--y) or (not (--z))))',
    'style(not (--x))',
    'style(--x: var(--y))',
    'style((--y: green) and (--x: 3))',
    'style(((--x: 3px) and (--y: 3)) or (not (--z: 6px)))',
    'media(screen)',
    'media(screen and (color))',
    'media(all and (min-width:500px))',
    'media((min-width : 500px))',
    'media(not (min-width : -100px))',
    'media(only screen and (color))',
    'media((min-width: 30em) and (max-width: 50em))',
    'supports(transform-origin: 5% 5%)',
    'supports(not (transform-origin: 10em 10em 10em))',
    'supports(display: table-cell)',
    'supports((display: table-cell))',
    'supports((display: table-cell) and (display: list-item))',
    'media(screen) and supports(display: table-cell)',
    'media(screen) and (supports(display: table-cell) or style(--x))',
    { a function that nobody knows is allowed, and is simply not true }
    'supports(general-enclosed)',
    'not (media(screen))',
    '(media(screen and (color))) and (style(--x))',
    '(media(screen and (color)) and style(--x)) or (style(not (--y)))',
    'style(style(--x))',
    'style(var(--x))',
    'style(attr(data-foo))',
    'style(var(--x): green) and style(var(--x): 3)',
    '(style(style(--x))) and (media((color)))');
var Text: UnicodeString;
begin
  for Text in kTests do EXPECT_TRUE(ParseQuery(Text), UTF8Encode(Text));
end;

{ one part that cannot be read makes all of it wrong }
procedure CSSIfParserTest_ConsumeInvalidCondition;
const
  kTests: array[0..5] of UnicodeString = (
    'invalid',
    'style(invalid) and invalid',
    'media(invalid) or invalid',
    'invalid or style(invalid)',
    'invalid or supports(invalid)',
    'supports(invalid) and invalid');
var Text: UnicodeString;
begin
  for Text in kTests do EXPECT_FALSE(ParseQuery(Text), UTF8Encode(Text));
end;

procedure RegisterTests;
begin
  TEST('CSSIfParserTest', 'ConsumeValidCondition', CSSIfParserTest_ConsumeValidCondition);
  TEST('CSSIfParserTest', 'ConsumeInvalidCondition', CSSIfParserTest_ConsumeInvalidCondition);
end;

end.
