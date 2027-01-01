{ blink.css_syntax_definition - what a property that the page made may be, such
  as "<length> | auto". After Chromium 150's
  third_party/blink/renderer/core/css/css_syntax_component.h,
  css/css_syntax_definition.*, css/css_syntax_string_parser.* and
  css/css_attr_type.*. Copyright 2015-2025 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. }
unit blink.css_syntax_definition;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value, blink.css_unit_type, blink.css_tokenizer, blink.css_parser_context;

type
  TCSSSyntaxType = (kTokenStream, kIdent, kLength, kNumber, kPercentage, kLengthPercentage, kColor, kImage, kUrl,
    kInteger,
    kAngle, kTime, kResolution, kTransformFunction, kTransformList, kCustomIdent, kString);

  TCSSSyntaxRepeat = (kNone, kSpaceSeparated, kCommaSeparated);

  TCSSSyntaxComponent = record
    SyntaxType: TCSSSyntaxType;
    { the word, of kIdent }
    Ident: UnicodeString;
    Repeat_: TCSSSyntaxRepeat;
    function ToString: UnicodeString;
    class operator Equal(const A, B: TCSSSyntaxComponent): Boolean;
  end;

  TCSSSyntaxDefinition = record
    Components: array of TCSSSyntaxComponent;
    { * }
    class function Universal: TCSSSyntaxDefinition; static;
    { number, length, percentage, angle, time or resolution }
    class function Numeric: TCSSSyntaxDefinition; static;
    { False if it is not one }
    class function Consume(var Stream: TCSSParserTokenStream; out Syntax: TCSSSyntaxDefinition): Boolean; static;
    { the text of syntax: in @property, where no space may be in <...>. False if it is not one }
    class function ParseText(const Text: UnicodeString; out Syntax: TCSSSyntaxDefinition): Boolean; static;
    { without | }
    class function ConsumeComponent(var Stream: TCSSParserTokenStream; out Syntax: TCSSSyntaxDefinition): Boolean;
      static;
    { nil if Text is something else }
    function Parse(const Text: UnicodeString; Context: TCSSParserContext; IsAnimationTainted: Boolean = False):
      TCSSValue;
    function IsUniversal: Boolean;
    function ContainsUrl: Boolean;
    function ToString: UnicodeString;
    class operator Equal(const A, B: TCSSSyntaxDefinition): Boolean;
  end;

  { what attr() makes of the text of an attribute }
  TCSSAttrType = record
    Kind: (kString, kUnit, kSyntax);
    { kUnknown if it is no unit, and then there is never a value }
    UnitType: TUnitType;
    Syntax: TCSSSyntaxDefinition;
    { False if there is none }
    class function Consume(var Stream: TCSSParserTokenStream; out Attr: TCSSAttrType): Boolean; static;
    function Parse(const Text: UnicodeString; Context: TCSSParserContext): TCSSValue;
  end;

implementation

uses blink.string_view, blink.atomic_string, blink.css_markup, blink.css_parser_mode, blink.css_value_keywords,
  blink.css_primitive_value, blink.css_values,
  blink.css_parsing_utils, blink.css_parsing_utils_images, blink.css_parsing_utils_effects, blink.css_variable_parser;

const
  kTypeNames: array[TCSSSyntaxType.kLength..TCSSSyntaxType.kString] of UnicodeString = ('length', 'number',
    'percentage',
    'length-percentage', 'color', 'image', 'url', 'integer', 'angle', 'time', 'resolution', 'transform-function',
    'transform-list', 'custom-ident', 'string');

{ --- TCSSSyntaxComponent }

function TCSSSyntaxComponent.ToString: UnicodeString;
begin
  case SyntaxType of
    TCSSSyntaxType.kTokenStream: Result := '*';
    TCSSSyntaxType.kIdent: Result := Ident;
    else Result := '<' + kTypeNames[SyntaxType] + '>';
  end;
  case Repeat_ of
    TCSSSyntaxRepeat.kSpaceSeparated: Result := Result + '+';
    TCSSSyntaxRepeat.kCommaSeparated: Result := Result + '#';
  end;
end;

class operator TCSSSyntaxComponent.Equal(const A, B: TCSSSyntaxComponent): Boolean;
begin
  Result := (A.SyntaxType = B.SyntaxType) and (A.Ident = B.Ident) and (A.Repeat_ = B.Repeat_);
end;

{ reads one, with the space after it }
function ConsumeSyntaxComponent(var Stream: TCSSParserTokenStream; out Component: TCSSSyntaxComponent): Boolean;
var State: TCSSParserTokenStream.TState;

  { length> after the sign <. }
  function TypeName: Boolean;
  var I: TCSSSyntaxType; Name: UnicodeString;
  begin
    Result := False;
    if Stream.Peek.GetType <> kIdentToken then Exit;
    Name := Stream.Peek.Value.ToString;
    for I := Low(kTypeNames) to High(kTypeNames) do
      if Name = kTypeNames[I] then
      begin
        Component.SyntaxType := I;
        Stream.Consume;
        if not AtDelimiter(Stream.Peek^, '>') then Exit;
        Stream.Consume;
        Exit(True);
      end;
  end;

  { A type between < and >, or a word that stands for itself. }
  function Single: Boolean;
  begin
    if AtDelimiter(Stream.Peek^, '<') then
    begin
      Stream.Consume;
      Exit(TypeName);
    end;
    Result := (Stream.Peek.GetType = kIdentToken) and not IsCSSWideKeyword(Stream.Peek.Id) and
      (Stream.Peek.Id <> TCSSValueID.kDefault);
    if not Result then Exit;
    Component.SyntaxType := TCSSSyntaxType.kIdent;
    Component.Ident := Stream.Consume.Value.ToString;
  end;

begin
  Component := Default(TCSSSyntaxComponent);
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Result := Single;
  if Result then
  begin
    if AtDelimiter(Stream.Peek^, '#') then Component.Repeat_ := TCSSSyntaxRepeat.kCommaSeparated
    else if AtDelimiter(Stream.Peek^, '+') then Component.Repeat_ := TCSSSyntaxRepeat.kSpaceSeparated;
    if Component.Repeat_ <> TCSSSyntaxRepeat.kNone then Stream.Consume;
    Stream.ConsumeWhitespace;
    { that is a list already }
    Result := (Component.SyntaxType <> TCSSSyntaxType.kTransformList) or (Component.Repeat_ = TCSSSyntaxRepeat.kNone);
  end;
  if Result then Exit;
  Stream.EnsureLookAhead;
  Stream.Restore(State);
end;

{ One value of this type. nil if there is none. }
function ConsumeSingleType(const Component: TCSSSyntaxComponent; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;
const kAll = TCSSValueRange.kAll;
begin
  Result := nil;
  case Component.SyntaxType of
    TCSSSyntaxType.kIdent:
      if (Stream.Peek.GetType = kIdentToken) and (Stream.Peek.Value.ToString = Component.Ident) then
      begin
        Stream.ConsumeIncludingWhitespace;
        Result := TCSSCustomIdentValue.Create(TAtomicString.Create(Component.Ident));
      end;
    { without the freedom of old pages }
    TCSSSyntaxType.kLength: Result := ConsumeLength(Stream, Context.WithMode(kHTMLStandardMode), kAll);
    TCSSSyntaxType.kLengthPercentage:
      Result := ConsumeLengthOrPercent(Stream, Context.WithMode(kHTMLStandardMode), kAll);
    TCSSSyntaxType.kColor: Result := ConsumeColor(Stream, Context.WithMode(kHTMLStandardMode));
    TCSSSyntaxType.kNumber: Result := ConsumeNumber(Stream, Context, kAll);
    TCSSSyntaxType.kPercentage: Result := ConsumePercent(Stream, Context, kAll);
    TCSSSyntaxType.kImage: Result := ConsumeImage(Stream, Context);
    TCSSSyntaxType.kUrl: Result := ConsumeUrl(Stream, Context);
    TCSSSyntaxType.kInteger: Result := ConsumeIntegerOrNumberCalc(Stream, Context, TCSSValueRange.kInteger);
    TCSSSyntaxType.kAngle: Result := ConsumeAngle(Stream, Context);
    TCSSSyntaxType.kTime: Result := ConsumeTime(Stream, Context, kAll);
    TCSSSyntaxType.kResolution: Result := ConsumeResolution(Stream, Context);
    TCSSSyntaxType.kTransformFunction: Result := ConsumeTransform(Stream, Context, False);
    TCSSSyntaxType.kTransformList: Result := ConsumeTransformList(Stream, Context, False);
    TCSSSyntaxType.kCustomIdent: Result := ConsumeCustomIdent(Stream);
    TCSSSyntaxType.kString: Result := ConsumeString(Stream);
  end;
end;

{ --- TCSSSyntaxDefinition }

{ Anything at all. }
class function TCSSSyntaxDefinition.Universal: TCSSSyntaxDefinition;
begin
  Result := Default(TCSSSyntaxDefinition);
  SetLength(Result.Components, 1);
end;

{ All kinds of numbers. }
class function TCSSSyntaxDefinition.Numeric: TCSSSyntaxDefinition;
var Stream: TCSSParserTokenStream;
begin
  Stream.Init('<number> | <length> | <percentage> | <angle> | <time> | <resolution>');
  Consume(Stream, Result);
end;

{ Types with | between them, as they are written in @function and attr(). }
class function TCSSSyntaxDefinition.Consume(var Stream: TCSSParserTokenStream; out Syntax: TCSSSyntaxDefinition):
  Boolean;
var State: TCSSParserTokenStream.TState; Component: TCSSSyntaxComponent; HasMore: Boolean;
begin
  Syntax := Default(TCSSSyntaxDefinition);
  if AtDelimiter(Stream.Peek^, '*') then
  begin
    Stream.ConsumeIncludingWhitespace;
    Syntax := Universal;
    Exit(True);
  end;
  Stream.EnsureLookAhead;
  State := Stream.Save;
  repeat
    if not ConsumeSyntaxComponent(Stream, Component) then
    begin
      Stream.EnsureLookAhead;
      Stream.Restore(State);
      Exit(False);
    end;
    SetLength(Syntax.Components, Length(Syntax.Components) + 1);
    Syntax.Components[High(Syntax.Components)] := Component;
    HasMore := AtDelimiter(Stream.Peek^, '|');
    if HasMore then Stream.ConsumeIncludingWhitespace;
  until not HasMore;
  Result := True;
end;

{ The same from the text of @property. The rules for spaces differ, so it is read character by character. }
class function TCSSSyntaxDefinition.ParseText(const Text: UnicodeString; out Syntax: TCSSSyntaxDefinition): Boolean;
var At: LongInt;

  { the end of the text is #0 }
  function Next: WideChar;
  begin
    if At < Length(Text) then Result := Text[At + 1] else Result := #0;
  end;

  procedure SkipSpace;
  begin
    while Next in [#9, #10, #12, #13, #32] do Inc(At);
  end;

  { What comes after <, up to and with the >. }
  function DataTypeName(var Component: TCSSSyntaxComponent): Boolean;
  var I: TCSSSyntaxType; Start: LongInt; Name: UnicodeString;
  begin
    Result := False;
    Start := At;
    while IsNameCodePoint(Next) do Inc(At);
    if Next <> '>' then Exit;
    Name := Copy(Text, Start + 1, At - Start);
    Inc(At);
    for I := Low(kTypeNames) to High(kTypeNames) do
      if Name = kTypeNames[I] then
      begin
        Component.SyntaxType := I;
        Exit(True);
      end;
  end;

  { The tokenizer knows about escapes, so a word is left to it. }
  function Word(var Component: TCSSSyntaxComponent): Boolean;
  var Tokenizer: TCSSTokenizer; Token: TCSSParserToken;
  begin
    if not (IsNameStartCodePoint(Next) or (Next = '\')) then Exit(False);
    Tokenizer.Init(Text, At);
    Token := Tokenizer.TokenizeSingle;
    Result := (Token.GetType = kIdentToken) and not IsCSSWideKeyword(Token.Id) and
      (Token.Id <> TCSSValueID.kDefault);
    if not Result then Exit;
    At := Tokenizer.Offset;
    Component.SyntaxType := TCSSSyntaxType.kIdent;
    Component.Ident := Token.Value.ToString;
  end;

  function OneComponent: Boolean;
  var Component: TCSSSyntaxComponent;
  begin
    Component := Default(TCSSSyntaxComponent);
    if Next = '<' then
    begin
      Inc(At);
      Result := DataTypeName(Component);
    end
    else
      Result := Word(Component);
    if not Result then Exit;
    if Component.SyntaxType <> TCSSSyntaxType.kTransformList then
    begin
      if Next = '+' then Component.Repeat_ := TCSSSyntaxRepeat.kSpaceSeparated
      else if Next = '#' then Component.Repeat_ := TCSSSyntaxRepeat.kCommaSeparated;
      if Component.Repeat_ <> TCSSSyntaxRepeat.kNone then Inc(At);
    end;
    SetLength(Syntax.Components, Length(Syntax.Components) + 1);
    Syntax.Components[High(Syntax.Components)] := Component;
  end;

begin
  Syntax := Default(TCSSSyntaxDefinition);
  At := 0;
  SkipSpace;
  if Next = '*' then
  begin
    Inc(At);
    SkipSpace;
    Syntax := Universal;
    Exit(At >= Length(Text));
  end;
  repeat
    SkipSpace;
    if not OneComponent then Exit(False);
    SkipSpace;
    if At >= Length(Text) then Exit(True);
    Inc(At);
  until Text[At] <> '|';
  Result := False;
end;

{ Only one type. }
class function TCSSSyntaxDefinition.ConsumeComponent(var Stream: TCSSParserTokenStream; out Syntax:
  TCSSSyntaxDefinition): Boolean;
var Component: TCSSSyntaxComponent;
begin
  Syntax := Default(TCSSSyntaxDefinition);
  Result := ConsumeSyntaxComponent(Stream, Component);
  if not Result then Exit;
  SetLength(Syntax.Components, 1);
  Syntax.Components[0] := Component;
end;

{ A value of this syntax. Each type is tried in turn, and the first that takes all of Text is it. }
function TCSSSyntaxDefinition.Parse(const Text: UnicodeString; Context: TCSSParserContext; IsAnimationTainted:
  Boolean):
  TCSSValue;
var Stream: TCSSParserTokenStream; Component: TCSSSyntaxComponent; Value: TCSSValue; List: TCSSValueList;
begin
  if IsUniversal then Exit(ParseUniversalSyntaxValue(Text, Context, IsAnimationTainted));
  for Component in Components do
  begin
    Stream.Init(Text);
    Stream.ConsumeWhitespace;
    if Component.Repeat_ = TCSSSyntaxRepeat.kNone then
    begin
      Result := ConsumeSingleType(Component, Stream, Context);
      if (Result <> nil) and Stream.AtEnd then Exit;
      Continue;
    end;
    if Component.Repeat_ = TCSSSyntaxRepeat.kSpaceSeparated then List := TCSSValueList.CreateSpaceSeparated
    else List := TCSSValueList.CreateCommaSeparated;
    repeat
      Value := ConsumeSingleType(Component, Stream, Context);
      if Value = nil then Break;
      List.Append(Value);
      if Stream.AtEnd then Exit(List);
    until (Component.Repeat_ = TCSSSyntaxRepeat.kCommaSeparated) and not ConsumeCommaIncludingWhitespace(Stream);
  end;
  Result := nil;
end;

function TCSSSyntaxDefinition.IsUniversal: Boolean;
begin
  Result := (Length(Components) = 1) and (Components[0].SyntaxType = TCSSSyntaxType.kTokenStream);
end;

{ Then the address of the sheet matters for the value. }
function TCSSSyntaxDefinition.ContainsUrl: Boolean;
var Component: TCSSSyntaxComponent;
begin
  for Component in Components do
    if Component.SyntaxType = TCSSSyntaxType.kUrl then Exit(True);
  Result := False;
end;

function TCSSSyntaxDefinition.ToString: UnicodeString;
var I: SizeInt;
begin
  Result := '';
  for I := 0 to High(Components) do
  begin
    if I > 0 then Result := Result + ' | ';
    Result := Result + Components[I].ToString;
  end;
end;

class operator TCSSSyntaxDefinition.Equal(const A, B: TCSSSyntaxDefinition): Boolean;
var I: SizeInt;
begin
  Result := Length(A.Components) = Length(B.Components);
  for I := 0 to High(A.Components) do Result := Result and (A.Components[I] = B.Components[I]);
end;

{ --- TCSSAttrType }

{ The type in attr(name type): a unit, number, raw-string, or type() with a syntax. }
class function TCSSAttrType.Consume(var Stream: TCSSParserTokenStream; out Attr: TCSSAttrType): Boolean;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Name: UnicodeString;

  { an angle, a time and so on, or a percentage }
  function IsUnitOfDimension(UnitType: TUnitType): Boolean;
  var Value: TCSSNumericLiteralValue;
  begin
    if UnitType = TUnitType.kUnknown then Exit(False);
    Value := TCSSNumericLiteralValue.Create(1, UnitType);
    Result := Value.IsLength or Value.IsAngle or Value.IsTime or
      (UnitType in [TUnitType.kHertz, TUnitType.kKilohertz]) or Value.IsFlex or Value.IsPercentage;
  end;

begin
  Result := True;
  Attr := Default(TCSSAttrType);
  if AtDelimiter(Stream.Peek^, '%') then
  begin
    Stream.Consume;
    Attr.Kind := kUnit;
    Attr.UnitType := TUnitType.kPercentage;
    Exit;
  end;
  if Stream.Peek.GetType = kIdentToken then
  begin
    Name := Stream.Peek.Value.ToString;
    if Name = 'raw-string' then
    begin
      Stream.Consume;
      Attr.Kind := kString;
      Exit;
    end;
    Attr.Kind := kUnit;
    if Name = 'number' then
    begin
      Stream.Consume;
      Attr.UnitType := TUnitType.kNumber;
      Exit;
    end;
    { A unit that is not known is no mistake: only the value cannot be used then. }
    Attr.UnitType := StringToUnitType(Stream.ConsumeIncludingWhitespace.Value);
    if not IsUnitOfDimension(Attr.UnitType) then Attr.UnitType := TUnitType.kUnknown;
    Exit;
  end;
  if Stream.Peek.FunctionId <> TCSSValueID.kType then Exit(False);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Attr.Kind := kSyntax;
  { An address out of an attribute is not allowed, as it could tell another server what is in the page. }
  Result := TCSSSyntaxDefinition.Consume(Stream, Attr.Syntax) and not Attr.Syntax.ContainsUrl and Guard.Release;
  Guard.Leave;
  if Result then Stream.ConsumeWhitespace;
end;

{ What is in the attribute as a value of this type. nil if it is none. }
function TCSSAttrType.Parse(const Text: UnicodeString; Context: TCSSParserContext): TCSSValue;
var Stream: TCSSParserTokenStream; Number: TCSSPrimitiveValue;
begin
  case Kind of
    kString: Result := TCSSStringValue.Create(Text);
    kSyntax: Result := Syntax.Parse(Text, Context);
    else
    begin
      Stream.Init(Text);
      Number := ConsumeNumber(Stream, Context, TCSSValueRange.kAll);
      if (UnitType = TUnitType.kUnknown) or not (Number is TCSSNumericLiteralValue) then Exit(nil);
      Result := TCSSNumericLiteralValue.Create(TCSSNumericLiteralValue(Number).DoubleValue, UnitType);
    end;
  end;
end;

end.
