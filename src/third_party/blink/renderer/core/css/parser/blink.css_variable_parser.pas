{ blink.css_variable_parser - reads values that are kept as they are written,
  and the functions in them that stand for something else. After Chromium
  150's third_party/blink/renderer/core/css/parser/css_variable_parser.*.
  Copyright 2015-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Nothing is counted for statistics. }
unit blink.css_variable_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_tokenizer, blink.css_parser_context, blink.css_value, blink.css_unparsed_values;

type
  TUnparsedOption = (
    { !important may follow }
    kAllowImportant,
    kAnimationTainted,
    { without var() and its like it is wrong }
    kMustContainReference,
    { braces may only be around all of it }
    kRestricted,
    kCommaEnds);
  TUnparsedOptions = set of TUnparsedOption;

{ --name }
function IsValidVariableName(const Token: TCSSParserToken): Boolean; overload;
function IsValidVariableName(const Name: UnicodeString): Boolean; overload;
{ is there "--name:" next? }
function StartsCustomPropertyDeclaration(var Stream: TCSSParserTokenStream): Boolean;

{ all up to the end. nil if it is wrong }
function ConsumeUnparsedDeclaration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Options:
  TUnparsedOptions; out IsImportant: Boolean): TCSSVariableData;

{ of a property that the page made. IsImportant: !important may follow, and there was one }
function ConsumeCustomDeclaration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsAnimationTainted:
  Boolean; out IsImportant: Boolean): TCSSValue;
{ the same, but words such as inherit are not taken for what they are }
function ParseDeclarationValue(const Text: UnicodeString; IsAnimationTainted: Boolean; Context: TCSSParserContext):
  TCSSUnparsedDeclarationValue;
{ of what may be all. nil for words such as inherit }
function ParseUniversalSyntaxValue(const Text: UnicodeString; Context: TCSSParserContext; IsAnimationTainted:
  Boolean):
  TCSSUnparsedDeclarationValue;

function StripTrailingWhitespaceAndComments(const Text: UnicodeString): UnicodeString;

implementation

uses blink.string_view, blink.string_functions, blink.css_parser_mode, blink.css_value_keywords,
  blink.css_syntax_definition,
  blink.css_property_parser, blink.css_if_parser;

type
  Kw = TCSSValueID;

{ Two hyphens and at least one more character. Two alone are reserved. }
function IsValidVariableName(const Name: UnicodeString): Boolean;
begin
  Result := (Length(Name) >= 3) and (Name[1] = '-') and (Name[2] = '-');
end;

function IsValidVariableName(const Token: TCSSParserToken): Boolean;
begin
  Result := (Token.GetType = kIdentToken) and IsValidVariableName(Token.Value.ToString);
end;

{ Does "--name:" come next? Nothing is read. }
function StartsCustomPropertyDeclaration(var Stream: TCSSParserTokenStream): Boolean;
var State: TCSSParserTokenStream.TState;
begin
  if not IsValidVariableName(Stream.Peek^) then Exit(False);
  State := Stream.Save;
  Stream.ConsumeIncludingWhitespace;
  Result := Stream.Peek.GetType = kColonToken;
  Stream.Restore(State);
end;

{ The text of a custom property is kept as it was written, but without what comes after its last token. To find that,
  comments and strings must be told apart from the front, since each can hold the signs of the other. }
function StripTrailingWhitespaceAndComments(const Text: UnicodeString): UnicodeString;
type
  TState = (kDefault, kInSingleQuote, kInDoubleQuote, kInComment);
var State: TState; I, Len: SizeInt; C, Next: WideChar;
begin
  Len := 0;
  State := TState.kDefault;
  I := 0;
  while I < Length(Text) do
  begin
    Inc(I);
    C := Text[I];
    Next := #0;
    if I < Length(Text) then Next := Text[I + 1];
    if State = TState.kInComment then
    begin
      if (C = '*') and (Next = '/') then
      begin
        Inc(I);
        State := TState.kDefault;
      end;
      Continue;
    end;
    if (State = TState.kDefault) and IsHTMLSpace(C) then Continue;
    { What comes after a backslash belongs to it, even if it is a space. }
    if (C = '\') and (I < Length(Text)) then
    begin
      Inc(I);
      if State = TState.kDefault then Len := I;
      Continue;
    end;
    if (State = TState.kDefault) and (C = '/') and (Next = '*') then
    begin
      Inc(I);
      State := TState.kInComment;
      Continue;
    end;
    Len := I;
    case State of
      TState.kDefault:
        if C = #39 then State := TState.kInSingleQuote
        else if C = '"' then State := TState.kInDoubleQuote;
      TState.kInSingleQuote: if C = #39 then State := TState.kDefault;
      TState.kInDoubleQuote: if C = '"' then State := TState.kDefault;
    end;
  end;
  Result := Copy(Text, 1, Len);
end;

{ up to something that ends a declaration, such as ! or ;. False if there is something wrong before that }
function ConsumeUnparsedValue(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsRestricted: Boolean;
  Stop: TCSSParserTokenType; var Features: TVariableDataFeatures):
  Boolean; forward;

{ to the end of the block }
function ConsumeFallback(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
begin
  Result := ConsumeUnparsedValue(Stream, Context, False, kEOFToken, Features) and Stream.AtEnd;
end;

{ var(--name, fallback). These functions only check that the text is good. What it stands for is worked out by the
  cascade, later and for each element. }
function ConsumeVariableReference(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if (Stream.Peek.GetType <> kIdentToken) or not IsValidVariableName(Stream.ConsumeIncludingWhitespace) then Exit(
    False);
  if Stream.AtEnd then Exit(True);
  if Stream.Peek.GetType <> kCommaToken then Exit(False);
  Stream.Consume;
  Result := ConsumeFallback(Stream, Context, Features);
end;

{ env(name 0 1, fallback). }
function ConsumeEnvVariableReference(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard; Token: TCSSParserToken;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if Stream.Peek.GetType <> kIdentToken then Exit(False);
  Stream.ConsumeIncludingWhitespace;
  if Stream.AtEnd then Exit(True);
  { which part of a screen that folds }
  while Stream.Peek.GetType = kNumberToken do
  begin
    Token := Stream.ConsumeIncludingWhitespace;
    if (Token.GetNumericValueType <> kIntegerValueType) or (Token.NumericValue < 0) then Exit(False);
  end;
  if Stream.AtEnd then Exit(True);
  if Stream.Peek.GetType <> kCommaToken then Exit(False);
  Stream.Consume;
  Result := ConsumeFallback(Stream, Context, Features);
end;

{ attr(name type, fallback). }
function ConsumeAttributeReference(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard; Attr: TCSSAttrType; HasType: Boolean;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if Stream.Peek.GetType <> kIdentToken then Exit(False);
  Stream.ConsumeIncludingWhitespace;
  if Stream.AtEnd then Exit(True);
  HasType := TCSSAttrType.Consume(Stream, Attr);
  if Stream.AtEnd and HasType then Exit(True);
  if Stream.Peek.GetType <> kCommaToken then Exit(False);
  Stream.ConsumeIncludingWhitespace;
  Result := Stream.AtEnd or ConsumeFallback(Stream, Context, Features);
end;

{ -internal-auto-base(a, b) }
function ConsumeInternalAutoBase(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if not ConsumeUnparsedValue(Stream, Context, False, kCommaToken, Features) or (
    Stream.Peek.GetType <> kCommaToken) then Exit(False);
  Stream.ConsumeIncludingWhitespace;
  Result := ConsumeUnparsedValue(Stream, Context, False, kCommaToken, Features) and Stream.AtEnd;
end;

{ if(style(--a: 1): x; else: y) }
function ConsumeIf(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
var
  Guard: TCSSParserTokenStream.TBlockGuard;
  Parser: TCSSIfParser;
begin
  Guard.Enter(Stream);
  Parser := TCSSIfParser.Create(Context);
  try
    Stream.ConsumeWhitespace;
    while Parser.ConsumeIfCondition(Stream) <> nil do
    begin
      if Stream.Peek.GetType <> kColonToken then Exit(False);
      Stream.ConsumeIncludingWhitespace;
      if not ConsumeUnparsedValue(Stream, Context, False, kEOFToken, Features) then Exit(False);
      if Stream.AtEnd then Exit(True);
      if Stream.Peek.GetType <> kSemicolonToken then Exit(False);
      Stream.ConsumeIncludingWhitespace;
      if Stream.AtEnd then Exit(True);
    end;
    Result := False;
  finally
    Parser.Free;
  end;
end;

{ --name(...) }
function ConsumeCustomFunction(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Features:
  TVariableDataFeatures): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard;

  { with braces around it there may be commas in it }
  function InBraces: Boolean;
  var BraceGuard: TCSSParserTokenStream.TBlockGuard;
  begin
    BraceGuard.Enter(Stream);
    Stream.ConsumeWhitespace;
    Result := not Stream.AtEnd and ConsumeUnparsedValue(Stream, Context, False, kEOFToken, Features);
  end;

begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  while not Stream.AtEnd do
  begin
    if Stream.Peek.GetType = kLeftBraceToken then
    begin
      if not InBraces then Exit(False);
    end
    { that is kept for arguments with a name }
    else if StartsCustomPropertyDeclaration(Stream) or not ConsumeUnparsedValue(Stream, Context, True, kCommaToken,
      Features) then
      Exit(False);
    if Stream.AtEnd then Break;
    if Stream.Peek.GetType <> kCommaToken then Exit(False);
    Stream.ConsumeIncludingWhitespace;
    if Stream.AtEnd or (Stream.Peek.GetType = kCommaToken) then Exit(False);
  end;
  Result := True;
end;

function ConsumeUnparsedValue(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsRestricted: Boolean;
  Stop: TCSSParserTokenType; var Features: TVariableDataFeatures):
  Boolean;
var Token: PCSSParserToken; Depth, TopLevelValues: LongInt; HasTopLevelBrace, HasError, IsTopLevel, IsReference:
  Boolean;
begin
  Depth := 0;
  TopLevelValues := 0;
  HasTopLevelBrace := False;
  HasError := False;
  while True do
  begin
    Token := Stream.Peek;
    if Token.GetType = kEOFToken then Break;
    Features := Features + ExtractFeatures(Token^);
    IsTopLevel := Depth = 0;
    if Token.GetBlockType = kBlockStart then
    begin
      IsReference := True;
      case Token.FunctionId of
        Kw.kInvalid:
          if IsDashedFunctionName(Token^) then
          begin
            if not ConsumeCustomFunction(Stream, Context, Features) then HasError := True;
          end
          else IsReference := False;
        Kw.kInherit: Exit(False);
        Kw.kIf: if not ConsumeIf(Stream, Context, Features) then HasError := True;
        Kw.kVar: if not ConsumeVariableReference(Stream, Context, Features) then HasError := True;
        Kw.kEnv: if not ConsumeEnvVariableReference(Stream, Context, Features) then HasError := True;
        Kw.kAttr: if not ConsumeAttributeReference(Stream, Context, Features) then HasError := True;
        Kw.kInternalAutoBase:
          if Context.Mode <> kUASheetMode then IsReference := False
          else if not ConsumeInternalAutoBase(Stream, Context, Features) then HasError := True;
        else IsReference := False;
      end;
      if IsReference then
      begin
        Include(Features, TVariableDataFeature.kReferences);
        Continue;
      end;
      Inc(Depth);
    end
    else if Token.GetBlockType = kBlockEnd then
    begin
      if Depth = 0 then Break;
      Dec(Depth);
    end
    else if (Token.GetType = Stop) and (Depth = 0) then Exit(not HasError)
    else
      case Token.GetType of
        kDelimiterToken: if (Token.Delimiter = '!') and (Depth = 0) then Exit(not HasError);
        kRightParenthesisToken, kRightBraceToken, kRightBracketToken, kBadStringToken, kBadUrlToken: HasError := True;
        kSemicolonToken: if Depth = 0 then Exit(not HasError);
      end;
    if HasError and IsTopLevel then Exit(False);
    if IsRestricted and IsTopLevel then
    begin
      Inc(TopLevelValues);
      if Token.GetType = kLeftBraceToken then HasTopLevelBrace := True;
      if HasTopLevelBrace and (TopLevelValues > 1) then Exit(False);
    end;
    Stream.ConsumeRaw;
  end;
  Result := not HasError;
end;

{ A value that holds a var() or is one of a custom property. It is only checked and kept as text, since its meaning is
  not known before the cascade. }
function ConsumeUnparsedDeclaration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Options:
  TUnparsedOptions; out IsImportant: Boolean): TCSSVariableData;
var Start, Finish: LongInt; Features: TVariableDataFeatures; Stop: TCSSParserTokenType; Text: UnicodeString; IsAtEnd:
  Boolean;
begin
  Result := nil;
  IsImportant := False;
  Stream.ConsumeWhitespace;
  Stream.EnsureLookAhead;
  Start := Stream.LookAheadOffset;
  Features := [];
  Stop := kEOFToken;
  if TUnparsedOption.kCommaEnds in Options then Stop := kCommaToken;
  if not ConsumeUnparsedValue(Stream, Context, TUnparsedOption.kRestricted in Options, Stop, Features) then Exit;
  if (TUnparsedOption.kMustContainReference in Options) and not (TVariableDataFeature.kReferences in Features) then
    Exit;
  Stream.EnsureLookAhead;
  Finish := Stream.LookAheadOffset;
  IsImportant := MaybeConsumeImportant(Stream, TUnparsedOption.kAllowImportant in Options);
  IsAtEnd := Stream.AtEnd or ((TUnparsedOption.kCommaEnds in Options) and (Stream.Peek.GetType = kCommaToken));
  { A few short properties that each double the one before could otherwise fill all the memory. }
  if not IsAtEnd or (Finish - Start > kMaxVariableLength) then Exit;
  Text := StripTrailingWhitespaceAndComments(Stream.StringRangeAt(Start, Finish - Start).ToString);
  Result := TCSSVariableData.Create(Text, TUnparsedOption.kAnimationTainted in Options, Features);
end;

{ --name: value. The words that work everywhere, such as inherit, work here too. }
function ConsumeCustomDeclaration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsAnimationTainted:
  Boolean; out IsImportant: Boolean): TCSSValue;
var Data: TCSSVariableData; Options: TUnparsedOptions;
begin
  Stream.EnsureLookAhead;
  Result := ConsumeCSSWideKeywordOnly(Stream, True, IsImportant);
  if Result <> nil then Exit;
  Options := [TUnparsedOption.kAllowImportant];
  if IsAnimationTainted then Include(Options, TUnparsedOption.kAnimationTainted);
  Data := ConsumeUnparsedDeclaration(Stream, Context, Options, IsImportant);
  if Data <> nil then Result := TCSSUnparsedDeclarationValue.Create(Data, Context);
end;

{ From a script or an animation, where there is no !important. }
function ParseDeclarationValue(const Text: UnicodeString; IsAnimationTainted: Boolean; Context: TCSSParserContext):
  TCSSUnparsedDeclarationValue;
var Stream: TCSSParserTokenStream; Data: TCSSVariableData; Options: TUnparsedOptions; IsImportant: Boolean;
begin
  Stream.Init(Text);
  Options := [];
  if IsAnimationTainted then Include(Options, TUnparsedOption.kAnimationTainted);
  Data := ConsumeUnparsedDeclaration(Stream, Context, Options, IsImportant);
  if Data = nil then Result := nil else Result := TCSSUnparsedDeclarationValue.Create(Data, Context);
end;

{ The value of a registered property with the syntax "*". }
function ParseUniversalSyntaxValue(const Text: UnicodeString; Context: TCSSParserContext; IsAnimationTainted:
  Boolean):
  TCSSUnparsedDeclarationValue;
var Stream: TCSSParserTokenStream; IsImportant: Boolean;
begin
  Stream.Init(Text);
  Stream.EnsureLookAhead;
  if ConsumeCSSWideKeywordOnly(Stream, False, IsImportant) <> nil then Exit(nil);
  Result := ParseDeclarationValue(Text, IsAnimationTainted, Context);
end;

end.
