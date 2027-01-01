{ svg_parser_utilities_unittest - after Chromium 150's
  third_party/blink/renderer/core/svg/svg_parser_utilities_test.cc. Copyright 2025 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. The test of the view box is written for BLAISE. }
unit svg_parser_utilities_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, gfx.geometry, blink.svg_parser_utilities, blink.svg_length;

{ how far it goes; at most one comma is passed }
procedure SkipOptionalSVGSpacesOrDelimiter;

  procedure Check(Expected: SizeInt; const Text: UnicodeString; Start: SizeInt; Delimiter: WideChar = ',');
  var Cursor: TSVGCursor; Whole: PWideChar;
  begin
    Cursor.Init(Text);
    Whole := Cursor.Current;
    Inc(Cursor.Current, Start);
    Cursor.SkipSpacesOrDelimiter(Delimiter);
    EXPECT_EQ(Expected, Cursor.Current - Whole);
  end;

begin
  Check(1, ',foo', 0);
  Check(3, '  ,foo', 0);
  Check(2, ', foo', 0);
  { begins at the second character }
  Check(1, '_foo', 1);
  Check(2, '  ', 0);
  Check(1, ',', 0);
  Check(0, '', 0);
  Check(3, '  /foo', 0, '/');
end;

procedure Numbers;

  { a text, its number, and how many characters are left }
  procedure Check(const Text: UnicodeString; const Expected: Single; Rest: SizeInt);
  var Cursor: TSVGCursor; Number: Single;
  begin
    Cursor.Init(Text);
    EXPECT_TRUE(Cursor.ParseNumber(Number), string(Text));
    EXPECT_DOUBLE_EQ(Expected, Number);
    EXPECT_EQ(Rest, Cursor.Stop - Cursor.Current);
  end;

  procedure CheckNone(const Text: UnicodeString);
  var Cursor: TSVGCursor; Number: Single;
  begin
    Cursor.Init(Text);
    EXPECT_FALSE(Cursor.ParseNumber(Number), string(Text));
  end;

begin
  Check('12', 12, 0);
  Check(' -1.5 , 3', -1.5, 1);
  { the second point begins a new number }
  Check('.5.25', 0.5, 3);
  Check('+2e3', 2000, 0);
  { so does the minus }
  Check('25e-2-7', 0.25, 2);
  { units, and not the powers of ten }
  Check('1em', 1, 2);
  Check('2ex', 2, 2);
  Check('1e', 1, 1);
  CheckNone('');
  CheckNone('a');
  { there must be a digit behind the point }
  CheckNone('1.');
  CheckNone('1e+');
  { too large for a single }
  CheckNone('1e39');
  CheckNone('99999999999999999999999999999999999999999');
end;

{ left, top, width and height }
procedure ViewBox;
var Box: TRectF;
begin
  EXPECT_TRUE(ParseViewBox('0 0,24 , 32 ', Box), 'spaces and commas');
  EXPECT_DOUBLE_EQ(24, Box.Width);
  EXPECT_DOUBLE_EQ(32, Box.Height);
  EXPECT_TRUE(ParseViewBox('-1-2+3.5.5', Box), 'nothing between');
  EXPECT_DOUBLE_EQ(-2, Box.Y);
  EXPECT_DOUBLE_EQ(0.5, Box.Height);
  EXPECT_FALSE(ParseViewBox('0 0 24', Box), 'too few');
  EXPECT_FALSE(ParseViewBox('0 0 24 24 5', Box), 'too many');
  EXPECT_FALSE(ParseViewBox('0 0 24 24,', Box), 'a comma at the end');
  EXPECT_FALSE(ParseViewBox('0 0 -24 24', Box), 'below 0');
  EXPECT_FALSE(ParseViewBox('', Box), 'nothing');
end;

procedure RegisterTests;
begin
  TEST('SvgParserUtilitiesTest', 'SkipOptionalSVGSpacesOrDelimiter', SkipOptionalSVGSpacesOrDelimiter);
  TEST('SvgParserUtilitiesTest', 'Numbers', Numbers);
  TEST('SvgParserUtilitiesTest', 'ViewBox', ViewBox);
end;

end.
