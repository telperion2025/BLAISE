{ css_values_unittest - reads some thousand declarations and compares them with
  what Chromium 150 makes of them. Most are from the css folder of the
  web-platform-tests project; the others are such declarations with something
  changed, and with var(), env() and attr(). See tools/css_values.py.

  Not among them, as they are not read yet: offset, offset-path, position-try,
  position-try-fallbacks, animation-range, path(), shape() and if().
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit css_values_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, base.strings.string_view, blink.string_view, blink.atomic_string, blink.css_parser_mode,
  blink.css_property_names, blink.css_tokenizer, blink.css_parser_context, blink.css_value, blink.css_property_value,
  blink.css_unparsed_values, blink.css_variable_parser, blink.css_property_parser;

type
  { a declaration, and what Chromium makes of it: empty if it does not know it }
  TCSSValueTest = record
    Name, Value, Answer: AnsiString;
  end;

const
  {$i css_values_data.inc}

{ as tools/css_values.py writes it: name:value, in the order of the names }
function Read(const Name, Text: UnicodeString; Context: TCSSParserContext): UnicodeString;
var
  ID: TCSSPropertyID;
  Stream: TCSSParserTokenStream;
  Properties: TCSSPropertyValues;
  Value: TCSSValue;
  IsImportant, HasText: Boolean;
  Lines: array of UnicodeString;
  Line: UnicodeString;
  I, J: LongInt;
begin
  Result := '';
  Properties.Clear;
  Stream.Init(Text);
  { an old name leads to the property that it stands for now }
  ID := UnresolvedCSSPropertyID(TStringView.Create(Name));
  if ID = TCSSPropertyID.kInvalid then Exit;
  { a variable, whose value is kept as text }
  if ID = TCSSPropertyID.kVariable then
  begin
    Value := ConsumeCustomDeclaration(Stream, Context, False, IsImportant);
    if Value = nil then Exit;
    Properties.AddCustom(TAtomicString.Create(Name), Value, IsImportant);
  end
  else if not ParsePropertyValue(ID, True, Stream, Context, Properties) then Exit;
  HasText := False;
  Lines := nil;
  { a short form sets several properties, which are put in order here }
  SetLength(Lines, Properties.Count);
  for I := 0 to Properties.Count - 1 do
  begin
    if ID = TCSSPropertyID.kVariable then Line := Name else Line := GetCSSPropertyName(Properties[I].ID);
    if Properties[I].IsImportant then Line := Line + '!';
    Value := Properties[I].Value;
    if Value.CssText <> '' then HasText := True;
    Line := Line + ':' + Value.CssText;
    J := I;
    while (J > 0) and (Lines[J - 1] > Line) do
    begin
      Lines[J] := Lines[J - 1];
      Dec(J);
    end;
    Lines[J] := Line;
  end;
  { without any text the value still waits for a var() }
  if HasText then
    for I := 0 to High(Lines) do
    begin
      if I > 0 then Result := Result + ' | ';
      Result := Result + Lines[I];
    end
  else
  begin
    Result := '=';
    if Value is TCSSPendingSubstitutionValue then
      Result := Result + TCSSPendingSubstitutionValue(Value).Value.CssText;
  end;
end;

{ all declarations one by one; the answer comes with the question, so that a
  failure can be understood }
procedure CSSValuesTest_AsInChromium;
var I: LongInt; Context: TCSSParserContext; Name, Value: UnicodeString;
begin
  Context := TCSSParserContext.Create(kHTMLStandardMode, True);
  for I := 0 to High(kCSSValueTests) do
  begin
    Name := UTF8Decode(kCSSValueTests[I].Name);
    Value := UTF8Decode(kCSSValueTests[I].Value);
    EXPECT_EQ(kCSSValueTests[I].Name + ': ' + kCSSValueTests[I].Value + ' is ' + kCSSValueTests[I].Answer,
      kCSSValueTests[I].Name + ': ' + kCSSValueTests[I].Value + ' is ' + UTF8Encode(Read(Name, Value, Context)));
  end;
end;

{ --- what only old pages may have }

{ wrong in a new page, but right in an old one }
procedure ExpectQuirk(const Name, Value, Quirks: UnicodeString);
begin
  EXPECT_EQ('', Read(Name, Value, TCSSParserContext.Create(kHTMLStandardMode, True)));
  EXPECT_EQ(Quirks, Read(Name, Value, TCSSParserContext.Create(kHTMLQuirksMode, True)));
end;

{ a length without a unit, and a colour without a # }
procedure CSSValuesTest_QuirksMode;
begin
  ExpectQuirk('width', '10', 'width:10px');
  ExpectQuirk('color', 'ff0000', 'color:rgb(255, 0, 0)');
  ExpectQuirk('font-size', '12', 'font-size:12px');
  ExpectQuirk('margin', '1 2', 'margin-bottom:1px | margin-left:2px | margin-right:2px | margin-top:1px');
  { not everywhere, though }
  EXPECT_EQ('', Read('border-radius', '10', TCSSParserContext.Create(kHTMLQuirksMode, True)));
  EXPECT_EQ('', Read('font', '12 a', TCSSParserContext.Create(kHTMLQuirksMode, True)));
end;

procedure RegisterTests;
begin
  TEST('CSSValuesTest', 'AsInChromium', CSSValuesTest_AsInChromium);
  TEST('CSSValuesTest', 'QuirksMode', CSSValuesTest_QuirksMode);
end;

end.
