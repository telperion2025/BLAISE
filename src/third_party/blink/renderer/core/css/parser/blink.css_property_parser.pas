{ blink.css_property_parser - reads the value of a property in a style sheet.
  After Chromium 150's
  third_party/blink/renderer/core/css/parser/css_property_parser.*. Copyright
  2015-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Which rule it is in is only told as far as it matters.
  - The descriptors of @font-face are not here yet.
  - The names of properties are looked up in blink.css_property_names, and
    those of values in blink.css_value_keywords. }
unit blink.css_property_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_property_names, blink.css_tokenizer, blink.css_parser_context, blink.css_value,
  blink.css_property_value;

type
  { where the property is }
  TPropertyPlace = (kStyle, kKeyframe, kPositionTry);

{ all up to the end of the stream, and !important too. False if it is wrong, and then
  nothing was added. Property may be an old
  name }
function ParsePropertyValue(Prop: TCSSPropertyID; AllowImportant: Boolean; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext; var Properties: TCSSPropertyValues;
  Place: TPropertyPlace = TPropertyPlace.kStyle): Boolean;

{ of a property that is no shorthand, without !important and var(). nil if it is wrong }
function ParseSingleValue(Prop: TCSSPropertyID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TCSSValue;

{ inherit and its like, if there is nothing after it. Else nil, and the stream is where it was }
function ConsumeCSSWideKeywordOnly(var Stream: TCSSParserTokenStream; AllowImportant: Boolean; out IsImportant:
  Boolean): TCSSValue;

{ is there !important? The space before it is read in any case }
function MaybeConsumeImportant(var Stream: TCSSParserTokenStream; IsAllowed: Boolean): Boolean;

implementation

uses blink.css_value_keywords, blink.css_unparsed_values, blink.css_parsing_utils, blink.css_longhands,
  blink.css_shorthands,
  blink.css_variable_parser;

{ True if !important was there. Otherwise the stream stays where it is. }
function MaybeConsumeImportant(var Stream: TCSSParserTokenStream; IsAllowed: Boolean): Boolean;
var State: TCSSParserTokenStream.TState;
begin
  Stream.ConsumeWhitespace;
  if Stream.AtEnd or not IsAllowed or not AtDelimiter(Stream.Peek^, '!') then Exit(False);
  State := Stream.Save;
  Stream.ConsumeIncludingWhitespace;
  Result := ConsumeIfIdent(Stream, 'important');
  if Result then Exit;
  Stream.EnsureLookAhead;
  Stream.Restore(State);
end;

{ inherit, initial, unset, revert or revert-layer, but only if it is all of the value. }
function ConsumeCSSWideKeywordOnly(var Stream: TCSSParserTokenStream; AllowImportant: Boolean; out IsImportant:
  Boolean): TCSSValue;
var State: TCSSParserTokenStream.TState;
begin
  IsImportant := False;
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Result := ConsumeCSSWideKeyword(Stream);
  if Result = nil then Exit;
  IsImportant := MaybeConsumeImportant(Stream, AllowImportant);
  if Stream.AtEnd then Exit;
  Stream.EnsureLookAhead;
  Stream.Restore(State);
  Result := nil;
end;

{ One value of a longhand, without anything else. }
function ParseSingleValue(Prop: TCSSPropertyID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TCSSValue;
begin
  Stream.ConsumeWhitespace;
  Result := ConsumeCSSWideKeyword(Stream);
  if Result = nil then
    Result := ParseLonghand(ResolveCSSPropertyID(Prop), Stream, Context, TCSSPropertyID.kInvalid, IsPropertyAlias(
      Prop));
  if not Stream.AtEnd then Result := nil;
end;

{ Reads the value of a declaration into Properties. A shorthand becomes one entry for each of its longhands. }
function ParsePropertyValue(Prop: TCSSPropertyID; AllowImportant: Boolean; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext; var Properties: TCSSPropertyValues;
  Place: TPropertyPlace): Boolean;
var
  Resolved: TCSSPropertyID;
  Flags: TCSSPropertyFlags;
  State: TCSSParserTokenStream.TState;
  First: SizeInt;
  IsImportant: Boolean;
  Value: TCSSValue;
  Data: TCSSVariableData;
  Unparsed: TCSSUnparsedDeclarationValue;

  { One value for all longhands of a shorthand. }
  procedure AddForAll(NewValue: TCSSValue);
  begin
    if IsShorthand(Resolved) then Properties.AddExpanded(Resolved, NewValue) else Properties.Add(Resolved, NewValue);
    if IsImportant then Properties.SetImportant(First);
  end;

  { Is the property allowed here? Most cannot be used in @position-try for example. }
  function InPlace: Boolean;
  begin
    case Place of
      TPropertyPlace.kKeyframe: Result := TCSSPropertyFlag.kValidForKeyframe in Flags;
      TPropertyPlace.kPositionTry: Result := TCSSPropertyFlag.kValidForPositionTry in Flags;
      else Result := True;
    end;
  end;

  { what comes after the value }
  function Finish: Boolean;
  begin
    IsImportant := MaybeConsumeImportant(Stream, AllowImportant);
    Result := Stream.AtEnd;
  end;

begin
  Result := True;
  Resolved := ResolveCSSPropertyID(Prop);
  Flags := PropertyData(Resolved).Flags;
  if TCSSPropertyFlag.kDescriptorOnly in Flags then Exit(False);
  First := Properties.Count;
  Stream.ConsumeWhitespace;
  { !important is let through here even where it is not allowed }
  Value := ConsumeCSSWideKeywordOnly(Stream, True, IsImportant);
  if Value <> nil then
  begin
    AddForAll(Value);
    Exit;
  end;
  if not InPlace then Exit(False);
  Stream.EnsureLookAhead;
  State := Stream.Save;
  if IsShorthand(Resolved) then
  begin
    if ParseShorthand(Resolved, Stream, Context, IsPropertyAlias(Prop), Properties) and Finish then
    begin
      if IsImportant then Properties.SetImportant(First);
      Exit;
    end;
    { It may have added some before it failed. }
    Properties.Shrink(First);
  end
  else
  begin
    Value := ParseLonghand(Resolved, Stream, Context, TCSSPropertyID.kInvalid, IsPropertyAlias(Prop));
    if (Value <> nil) and Finish then
    begin
      AddForAll(Value);
      Exit;
    end;
  end;
  { perhaps there is something in it whose value is not known yet }
  Stream.EnsureLookAhead;
  Stream.Restore(State);
  Data := ConsumeUnparsedDeclaration(Stream, Context, [TUnparsedOption.kAllowImportant,
    TUnparsedOption.kMustContainReference,
    TUnparsedOption.kRestricted], IsImportant);
  if Data = nil then Exit(False);
  Unparsed := TCSSUnparsedDeclarationValue.Create(Data, Context);
  if IsShorthand(Resolved) then AddForAll(TCSSPendingSubstitutionValue.Create(Resolved, Unparsed))
  else AddForAll(Unparsed);
end;

end.
