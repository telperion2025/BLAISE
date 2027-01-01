{ blink.css_value_text - values of CSS that stand alone in a text, as in an attribute or what a script gives. After
  ParseSingleValue, ParseColor and ParseSystemColor of Chromium 150's core/css/parser/css_parser.*. Copyright 2014-2024
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.css_value_text;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.color, blink.css_property_names, blink.css_value, blink.css_parser_context;

{ of a property that is no shorthand. nil if it is wrong, or if there is more }
function ParseValueText(Prop: TCSSPropertyID; const Text: UnicodeString; Context: TCSSParserContext): TCSSValue;
{ also of the system, and what is made from others. CurrentColor is what currentcolor is }
function ParseColorText(const Text: UnicodeString; const CurrentColor: TColor; out Color: TColor;
  IsDark: Boolean = False): Boolean;

implementation

uses
  base.strings.string_view, blink.css_parser_mode, blink.css_tokenizer, blink.css_property_parser,
  blink.style_color, blink.media_values;

{ For scripts and attributes that bring one value as text. "inherit" and its like are fine for every property. }
function ParseValueText(Prop: TCSSPropertyID; const Text: UnicodeString; Context: TCSSParserContext): TCSSValue;
var
  Stream: TCSSParserTokenStream;
  IsImportant: Boolean;
begin
  Stream.Init(Text);
  Stream.ConsumeWhitespace;
  Result := ConsumeCSSWideKeywordOnly(Stream, False, IsImportant);
  if Result <> nil then
    Exit;
  Result := ParseSingleValue(Prop, Stream, Context);
  if Result = nil then
    Exit;
  Stream.ConsumeWhitespace;
  if not Stream.AtEnd then
    Result := nil;
end;

{ For places outside of style sheets, such as a canvas. The size of the window does not matter to a color, so any will
  do. }
function ParseColorText(const Text: UnicodeString; const CurrentColor: TColor; out Color: TColor;
  IsDark: Boolean): Boolean;
var
  Value: TCSSValue;
  Context: TColorContext;
begin
  if (Text <> '') and (Text[1] = '#') and Color.SetFromString(Text) then
    Exit(True);
  Value := ParseValueText(TCSSPropertyID.kColor, Text, TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode));
  if (Value = nil) or (Value is TCSSWideKeywordValue) then
  begin
    Color := TColor.FromRGBA32(0);
    Exit(False);
  end;
  Context := Default(TColorContext);
  Context.IsDark := IsDark;
  Context.Resolver := TMediaValues.Create(TMediaValuesData.Create(800, 600));
  Color := ResolveColor(ComputeColor(Value, Context), CurrentColor);
  Context.Resolver.Free;
  Result := True;
end;

end.
