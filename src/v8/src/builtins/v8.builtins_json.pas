{ v8.builtins_json - JSON.parse, JSON.stringify and JSON.rawJSON. After Chromium 150's v8/src/json/json-parser.*,
  json-stringifier.*, v8/src/objects/js-raw-json.cc and v8/src/builtins/builtins-json.cc. Copyright 2016 the V8 project
  authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: V8 has a quick way for simple objects and a slow one for all others. Here is one way. A text
  that is nested too deeply for the stack is an error, where V8 goes on without the stack. }
unit v8.builtins_json;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

procedure InstallJSON;
{ throws a SyntaxError if it is not JSON }
function ParseJSON(Text: TTagged): TTagged;
{ undefined if the value has no JSON }
function StringifyJSON(Value, Replacer, Space: TTagged): TTagged;

implementation

uses
  v8.builtins, v8.builtins_array, v8.compiler, v8.contexts, v8.execution, v8.install, v8.isolate, v8.js_objects,
  v8.map, v8.message_template, v8.messages, v8.object_, v8.roots, v8.string_;

{ --- reading --- }

type
  TJsonToken = (kNumber, kString, kLeftBrace, kRightBrace, kLeftBracket, kRightBracket, kTrue, kFalse, kNull,
    kWhitespace, kColon, kComma, kIllegal, kEnd);

  TJsonParser = record
    Source: TTagged;
    Text: TChars;
    Position: LongInt;
    Next: TJsonToken;
    { whether it notes from which text each value came }
    HasNodes: Boolean;
    procedure Init(ASource: TTagged);
    function TokenAt(Index: LongInt): TJsonToken;
    procedure NextToken;
    function Accept(Token: TJsonToken): Boolean;
    procedure Expect(Token: TJsonToken; Template: TMessageTemplate);
    procedure FailWith(Template: TMessageTemplate);
    procedure FailAtToken(Token: TJsonToken);
    procedure FailHere;
    procedure ScanLiteral(Literal: PAnsiChar);
    { from behind the first quote }
    function ScanString: TTagged;
    function ParseNumber: TTagged;
    function ParseArray(out Node: TTagged): TTagged;
    function ParseObject(out Node: TTagged): TTagged;
    function ParseValue(out Node: TTagged): TTagged;
    function ParseWhole(out Node: TTagged): TTagged;
    procedure CheckRaw;
  end;

procedure TJsonParser.Init(ASource: TTagged);
begin
  Source := ASource;
  Text := Chars(ASource);
  Position := 0;
  HasNodes := False;
end;

{ the first character says what comes }
function TokenOf(C: LongWord): TJsonToken;
begin
  case C of
    Ord('"'): Result := TJsonToken.kString;
    Ord('-'), Ord('0')..Ord('9'): Result := TJsonToken.kNumber;
    9, 10, 13, 32: Result := TJsonToken.kWhitespace;
    Ord('{'): Result := TJsonToken.kLeftBrace;
    Ord('}'): Result := TJsonToken.kRightBrace;
    Ord('['): Result := TJsonToken.kLeftBracket;
    Ord(']'): Result := TJsonToken.kRightBracket;
    Ord(':'): Result := TJsonToken.kColon;
    Ord(','): Result := TJsonToken.kComma;
    Ord('t'): Result := TJsonToken.kTrue;
    Ord('f'): Result := TJsonToken.kFalse;
    Ord('n'): Result := TJsonToken.kNull;
  else
    Result := TJsonToken.kIllegal;
  end;
end;

{ only looks, and moves nothing }
function TJsonParser.TokenAt(Index: LongInt): TJsonToken;
begin
  if Index >= Text.Length then
    Result := TJsonToken.kEnd
  else
    Result := TokenOf(CharAt(Text, Index));
end;

{ passes over spaces }
procedure TJsonParser.NextToken;
begin
  repeat
    Next := TokenAt(Position);
    if Next <> TJsonToken.kWhitespace then
      Exit;
    Inc(Position);
  until False;
end;

{ takes it if it is there }
function TJsonParser.Accept(Token: TJsonToken): Boolean;
begin
  NextToken;
  Result := Next = Token;
  if Result then
    Inc(Position);
end;

procedure TJsonParser.Expect(Token: TJsonToken; Template: TMessageTemplate);
begin
  NextToken;
  if Next <> Token then
    FailWith(Template);
  Inc(Position);
end;

{ the error points at the place in the text }
procedure ThrowAt(const P: TJsonParser; Template: TMessageTemplate; A, B, C: TTagged);
begin
  ThrowSyntaxErrorAt(NewScript(P.Source, UndefinedValue, 0), P.Position, P.Position + 1, Template, A, B, C);
end;

procedure TJsonParser.FailWith(Template: TMessageTemplate);
var
  I, Line, LineStart: LongInt;
  C: LongWord;
begin
  { the message has the line and the column too }
  Line := 1;
  LineStart := 0;
  I := 0;
  while I < Position do
  begin
    C := CharAt(Text, I);
    { these two together end one line }
    if (C = 13) and (I < Position - 1) and (CharAt(Text, I + 1) = 10) then
      Inc(I);
    if (C = 13) or (C = 10) then
    begin
      Inc(Line);
      LineStart := I + 1;
    end;
    Inc(I);
  end;
  ThrowAt(Self, Template, Smi(Position), Smi(Line), Smi(1 + Position - LineStart));
end;

procedure TJsonParser.FailAtToken(Token: TJsonToken);
const
  { characters before and behind the error that the message shows }
  kContext = 10;
var
  C: TTagged;
  Count: LongInt;
begin
  case Token of
    TJsonToken.kEnd: FailWith(TMessageTemplate.kJsonParseUnexpectedEOS);
    TJsonToken.kNumber: FailWith(TMessageTemplate.kJsonParseUnexpectedTokenNumber);
    TJsonToken.kString: FailWith(TMessageTemplate.kJsonParseUnexpectedTokenString);
  end;
  { somebody has forgotten to make text of an object, which has a message of its own }
  if StringEquals(Source, Str[sObjectObject]) or StringEquals(Source, Str[sUndefined]) or
    StringEquals(Source, Str[sInfinity]) or StringEquals(Source, Str[sNaN]) then
    ThrowAt(Self, TMessageTemplate.kJsonParseShortString, Source, 0, 0);
  C := StringFromCharCode(CharAt(Text, Position));
  Count := Text.Length;
  { a short text is shown whole }
  if Count < 2 * kContext + 1 then
    ThrowAt(Self, TMessageTemplate.kJsonParseUnexpectedTokenShortString, C, Source, 0)
  else if Position < kContext then
    ThrowAt(Self, TMessageTemplate.kJsonParseUnexpectedTokenStartStringWithContext, C, SubString(Source, 0,
      Position + kContext), 0)
  else if Position < Count - kContext then
    ThrowAt(Self, TMessageTemplate.kJsonParseUnexpectedTokenSurroundStringWithContext, C, SubString(Source,
      Position - kContext, Position + kContext), 0)
  else
    ThrowAt(Self, TMessageTemplate.kJsonParseUnexpectedTokenEndStringWithContext, C, SubString(Source,
      Position - kContext, Count), 0);
end;

procedure TJsonParser.FailHere;
begin
  FailAtToken(TokenAt(Position));
end;

procedure TJsonParser.ScanLiteral(Literal: PAnsiChar);
begin
  while Literal^ <> #0 do
  begin
    if (Position >= Text.Length) or (CharAt(Text, Position) <> Ord(Literal^)) then
      FailHere;
    Inc(Position);
    Inc(Literal);
  end;
end;

function HexDigit(C: LongWord): LongInt;
begin
  case C of
    Ord('0')..Ord('9'): Result := C - Ord('0');
    Ord('a')..Ord('f'): Result := C - Ord('a') + 10;
    Ord('A')..Ord('F'): Result := C - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function TJsonParser.ScanString: TTagged;
var
  Start, I, Digit: LongInt;
  C, Value: LongWord;
  B: TStringBuilder;
  HasEscapes: Boolean;
begin
  Start := Position;
  HasEscapes := False;
  repeat
    if Position >= Text.Length then
      FailWith(TMessageTemplate.kJsonParseUnterminatedString);
    C := CharAt(Text, Position);
    if C = Ord('"') then
    begin
      Inc(Position);
      { the usual case: a piece of the source as it is }
      if not HasEscapes then
        Exit(SubString(Source, Start, Position - 1));
      B.AddChars(Text, Start, Position - 1);
      Exit(B.Finish);
    end;
    { line breaks and the like need a backslash }
    if C < 32 then
      FailWith(TMessageTemplate.kJsonParseBadControlCharacter);
    if C <> Ord('\') then
    begin
      Inc(Position);
      Continue;
    end;
    { from here on the text has to be put together }
    if not HasEscapes then
      B.Init;
    HasEscapes := True;
    B.AddChars(Text, Start, Position);
    Inc(Position);
    if (Position >= Text.Length) or (CharAt(Text, Position) > 255) then
      FailHere;
    C := CharAt(Text, Position);
    case C of
      Ord('"'), Ord('\'), Ord('/'): Value := C;
      Ord('b'): Value := 8;
      Ord('t'): Value := 9;
      Ord('n'): Value := 10;
      Ord('f'): Value := 12;
      Ord('r'): Value := 13;
      Ord('u'):
        begin
          Value := 0;
          for I := 1 to 4 do
          begin
            Inc(Position);
            Digit := -1;
            if Position < Text.Length then
              Digit := HexDigit(CharAt(Text, Position));
            if Digit < 0 then
              FailWith(TMessageTemplate.kJsonParseBadUnicodeEscape);
            Value := Value * 16 + LongWord(Digit);
          end;
        end;
    else
      FailWith(TMessageTemplate.kJsonParseBadEscapedCharacter);
      Value := 0;
    end;
    { half a character is allowed here }
    B.AddChar(Value);
    Inc(Position);
    Start := Position;
  until False;
end;

function TJsonParser.ParseNumber: TTagged;
var
  Start, Value: LongInt;
  IsNegative: Boolean;

  function IsDigit: Boolean;
  begin
    Result := (Position < Text.Length) and (LongWord(CharAt(Text, Position) - Ord('0')) <= 9);
  end;

  function IsAt(C: AnsiChar): Boolean;
  begin
    Result := (Position < Text.Length) and (CharAt(Text, Position) = Ord(C));
  end;

begin
  Start := Position;
  IsNegative := IsAt('-');
  if IsNegative then
    Inc(Position);
  Value := 0;
  if IsAt('0') then
  begin
    Inc(Position);
    { 01 is not JSON }
    if IsDigit then
      FailAtToken(TJsonToken.kNumber);
  end
  else
  begin
    if not IsDigit then
      FailWith(TMessageTemplate.kJsonParseNoNumberAfterMinusSign);
    while IsDigit do
    begin
      { more is not needed, as large numbers do not take the short way }
      if Value < 100000000 then
        Value := Value * 10 + LongInt(CharAt(Text, Position)) - Ord('0');
      Inc(Position);
    end;
  end;
  { a whole number that is small. This is by far the most frequent case }
  if not IsAt('.') and not IsAt('e') and not IsAt('E') and (Position - Start <= 9) and
    ((Value <> 0) or not IsNegative) then
  begin
    if IsNegative then
      Value := -Value;
    Exit(Smi(Value));
  end;
  if IsAt('.') then
  begin
    Inc(Position);
    if not IsDigit then
      FailWith(TMessageTemplate.kJsonParseUnterminatedFractionalNumber);
    while IsDigit do
      Inc(Position);
  end;
  if IsAt('e') or IsAt('E') then
  begin
    Inc(Position);
    if IsAt('-') or IsAt('+') then
      Inc(Position);
    if not IsDigit then
      FailWith(TMessageTemplate.kJsonParseExponentPartMissingNumber);
    while IsDigit do
      Inc(Position);
  end;
  { all others are made out of their text }
  Result := NewNumber(StringToNumber(SubString(Source, Start, Position)));
end;

{ Nodes are the text of a simple value, and for arrays and objects one with a pair of a node and the value under each
  key }
function NewPair(Node, Value: TTagged): TTagged;
begin
  Result := NewFixedArray(2);
  FixedArray(Result).Items[0] := Node;
  FixedArray(Result).Items[1] := Value;
end;

function TJsonParser.ParseArray(out Node: TTagged): TTagged;
var
  Value, ValueNode: TTagged;
begin
  Node := UndefinedValue;
  Result := NewArray([]);
  if HasNodes then
    Node := NewArray([]);
  { behind the bracket }
  Inc(Position);
  if Accept(TJsonToken.kRightBracket) then
    Exit;
  repeat
    Value := ParseValue(ValueNode);
    ArrayPush(Result, Value);
    if HasNodes then
      ArrayPush(Node, NewPair(ValueNode, Value));
  until not Accept(TJsonToken.kComma);
  Expect(TJsonToken.kRightBracket, TMessageTemplate.kJsonParseExpectedCommaOrRBrack);
end;

function TJsonParser.ParseObject(out Node: TTagged): TTagged;
var
  Value, ValueNode: TTagged;
  Key: TPropertyKey;
  Template: TMessageTemplate;
begin
  Node := UndefinedValue;
  Result := NewPlainObject;
  if HasNodes then
    Node := NewObjectWithPrototype(NullValue);
  Inc(Position);
  if Accept(TJsonToken.kRightBrace) then
    Exit;
  { a brace may only come right behind the first one. After a comma there has to be a name }
  Template := TMessageTemplate.kJsonParseExpectedPropNameOrRBrace;
  repeat
    Expect(TJsonToken.kString, Template);
    Template := TMessageTemplate.kJsonParseExpectedDoubleQuotedPropertyName;
    Key := ToPropertyKey(ScanString);
    Expect(TJsonToken.kColon, TMessageTemplate.kJsonParseExpectedColonAfterPropertyName);
    Value := ParseValue(ValueNode);
    { a name that comes twice has the last value }
    CreateDataProperty(Result, Key, Value, TShouldThrow.kDontThrow);
    if HasNodes then
      CreateDataProperty(Node, Key, NewPair(ValueNode, Value), TShouldThrow.kDontThrow);
  until not Accept(TJsonToken.kComma);
  Expect(TJsonToken.kRightBrace, TMessageTemplate.kJsonParseExpectedCommaOrRBrace);
end;

function TJsonParser.ParseValue(out Node: TTagged): TTagged;
var
  Start: LongInt;
begin
  { arrays within arrays could go on without end }
  CheckStack;
  NextToken;
  Start := Position;
  Result := 0;
  case Next of
    TJsonToken.kNumber:
      Result := ParseNumber;
    TJsonToken.kString:
      begin
        Inc(Position);
        Result := ScanString;
      end;
    TJsonToken.kTrue:
      begin
        ScanLiteral('true');
        Result := TrueValue;
      end;
    TJsonToken.kFalse:
      begin
        ScanLiteral('false');
        Result := FalseValue;
      end;
    TJsonToken.kNull:
      begin
        ScanLiteral('null');
        Result := NullValue;
      end;
    TJsonToken.kLeftBrace:
      Exit(ParseObject(Node));
    TJsonToken.kLeftBracket:
      Exit(ParseArray(Node));
  else
    FailHere;
  end;
  Node := UndefinedValue;
  if HasNodes then
    Node := SubString(Source, Start, Position);
end;

function TJsonParser.ParseWhole(out Node: TTagged): TTagged;
begin
  Result := ParseValue(Node);
  Expect(TJsonToken.kEnd, TMessageTemplate.kJsonParseUnexpectedNonWhiteSpaceCharacter);
end;

{ a text that is given out as it is may only be one simple value }
procedure TJsonParser.CheckRaw;
var
  Node: TTagged;
begin
  Next := TokenAt(Position);
  if Next = TJsonToken.kEnd then
    ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidRawJsonValue);
  if not (Next in [TJsonToken.kString, TJsonToken.kNumber, TJsonToken.kTrue, TJsonToken.kFalse, TJsonToken.kNull]) then
    FailHere;
  ParseValue(Node);
  if Position < Text.Length then
    ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidRawJsonValue);
end;

function ParseJSON(Text: TTagged): TTagged;
var
  P: TJsonParser;
  Node: TTagged;
begin
  P.Init(Text);
  Result := P.ParseWhole(Node);
end;

{ --- the function that looks at each value that was read --- }

{ Pair is what was read under this key, or 0 }
function Internalize(Holder: TTagged; const Key: TPropertyKey; Reviver, Pair: TTagged): TTagged;
var
  Value, Context, Keys, Node: TTagged;
  I, Length: Double;
  J: LongInt;

  { the pair under a key of the node }
  function PairAt(const K: TPropertyKey): TTagged;
  var
    P: TOwnProperty;
  begin
    Result := 0;
    if (Node <> 0) and IsReceiver(Node) and GetOwn(Node, K, P) and HasType(P.Value, TInstanceType.FIXED_ARRAY) then
      Result := P.Value;
  end;

  procedure Visit(const K: TPropertyKey);
  var
    NewValue: TTagged;
  begin
    NewValue := Internalize(Value, K, Reviver, PairAt(K));
    if NewValue = UndefinedValue then
      DeleteProperty(Value, K, TShouldThrow.kDontThrow)
    else
      CreateDataProperty(Value, K, NewValue, TShouldThrow.kDontThrow);
  end;

begin
  CheckStack;
  Value := GetProperty(Holder, Key, Holder);
  Node := 0;
  { only if it is still what was read. The function may have changed it before its turn came }
  if (Pair <> 0) and SameValue(FixedArray(Pair).Items[1], Value) then
    Node := FixedArray(Pair).Items[0];
  if IsReceiver(Value) then
    if IsArray(Value) then
    begin
      { those within come first }
      Length := LengthOfArrayLike(Value);
      I := 0;
      while I < Length do
      begin
        Visit(KeyOfNumber(I));
        I := I + 1;
      end;
    end
    else
    begin
      Keys := OwnPropertyKeys(Value, [TKeyFilter.kStrings, TKeyFilter.kEnumerable]);
      for J := 0 to FixedArray(Keys).Length - 1 do
        Visit(ToPropertyKey(FixedArray(Keys).Items[J]));
    end;
  { the function also gets the text from which a simple value was made }
  Context := NewPlainObject;
  if (Node <> 0) and IsString(Node) then
    CreateDataProperty(Context, KeyOfName(Str[sSource]), Node, TShouldThrow.kDontThrow);
  Result := Call(Reviver, Holder, ToString(KeyToValue(Key)), Value, Context);
end;

function JSONParse(const A: TArguments): TTagged;
var
  P: TJsonParser;
  Text, Node, Holder: TTagged;
begin
  Text := ToString(A[0]);
  P.Init(Text);
  P.HasNodes := IsCallable(A[1]);
  Result := P.ParseWhole(Node);
  if not P.HasNodes then
    Exit;
  { the outermost value is in an object too, under an empty name }
  Holder := NewPlainObject;
  CreateDataProperty(Holder, KeyOfName(EmptyString), Result, TShouldThrow.kDontThrow);
  Result := Internalize(Holder, KeyOfName(EmptyString), A[1], NewPair(Node, Result));
end;

{ --- writing --- }

type
  { the objects around the one that is written }
  PLevel = ^TLevel;
  TLevel = record
    Previous: PLevel;
    Key, Value: TTagged;
  end;

  TJsonWriter = record
    Text: TStringBuilder;
    { 0 if there is none }
    Replacer, Keys, Gap: TTagged;
    Depth: LongInt;
    Innermost: PLevel;
    procedure Init(AReplacer, Space: TTagged);
    procedure SetKeys(List: TTagged);
    procedure SetGap(Space: TTagged);
    procedure NewLine;
    procedure WriteString(V: TTagged);
    procedure CheckCircle(Key, Value: TTagged);
    { Keys are strings, or small numbers for elements of arrays. False if the value has no JSON; then it has written
      nothing. If IsProperty then the key comes before the value }
    function Write(Value, Key: TTagged; IsProperty, IsFirst: Boolean): Boolean;
    procedure WriteArray(V, Key: TTagged);
    procedure WriteObject(V, Key: TTagged);
  end;

procedure TJsonWriter.Init(AReplacer, Space: TTagged);
begin
  Text.Init(256);
  Replacer := 0;
  Keys := 0;
  Gap := 0;
  Depth := 0;
  Innermost := nil;
  if IsCallable(AReplacer) then
    Replacer := AReplacer
  else if IsArray(AReplacer) then
    SetKeys(AReplacer);
  SetGap(Space);
end;

{ the names that are wanted, each of them once }
procedure TJsonWriter.SetKeys(List: TTagged);
var
  Seen, V: TTagged;
  I, Length: Double;
  K: TPropertyKey;
begin
  Keys := NewArray([]);
  Seen := NewObjectWithPrototype(NullValue);
  Length := LengthOfArrayLike(List);
  I := 0;
  while I < Length do
  begin
    V := GetProperty(List, KeyOfNumber(I), List);
    I := I + 1;
    { objects around numbers and texts count like these }
    if IsNumber(V) or HasType(V, TInstanceType.JS_PRIMITIVE_WRAPPER) and
      (IsString(PJSPrimitiveWrapper(At(V)).Value) or IsNumber(PJSPrimitiveWrapper(At(V)).Value)) then
      V := ToString(V)
    else if not IsString(V) then
      Continue;
    K := ToPropertyKey(V);
    if HasOwnProperty(Seen, K) then
      Continue;
    CreateDataProperty(Seen, K, TrueValue, TShouldThrow.kDontThrow);
    ArrayPush(Keys, V);
  end;
end;

{ what each level is moved in by. A number means so many spaces }
procedure TJsonWriter.SetGap(Space: TTagged);
const
  kMaximum = 10;
var
  B: TStringBuilder;
  Count: Double;
begin
  if HasType(Space, TInstanceType.JS_PRIMITIVE_WRAPPER) then
    if IsString(PJSPrimitiveWrapper(At(Space)).Value) then
      Space := ToString(Space)
    else if IsNumber(PJSPrimitiveWrapper(At(Space)).Value) then
      Space := ToNumber(Space);
  if IsString(Space) then
  begin
    if StringLength(Space) > kMaximum then
      Space := SubString(Space, 0, kMaximum);
    if StringLength(Space) > 0 then
      Gap := Space;
  end
  else if IsNumber(Space) then
  begin
    Count := ToInteger(Space);
    if Count > kMaximum then
      Count := kMaximum;
    if Count < 1 then
      Exit;
    B.Init;
    while Count > 0 do
    begin
      B.AddChar(Ord(' '));
      Count := Count - 1;
    end;
    Gap := B.Finish;
  end;
end;

{ without a gap all is on one line }
procedure TJsonWriter.NewLine;
var
  I: LongInt;
begin
  if Gap = 0 then
    Exit;
  Text.AddChar(10);
  for I := 1 to Depth do
    Text.AddString(Gap);
end;

procedure TJsonWriter.WriteString(V: TTagged);
const
  kHex: array[0..15] of AnsiChar = '0123456789abcdef';
var
  T: TChars;
  I, Start: LongInt;
  C: LongWord;
  Escape: AnsiChar;
begin
  Text.AddChar(Ord('"'));
  T := Chars(V);
  Start := 0;
  I := 0;
  while I < T.Length do
  begin
    C := CharAt(T, I);
    { written as it is }
    if (C >= 32) and (C <> Ord('"')) and (C <> Ord('\')) and ((C < $D800) or (C > $DFFF)) then
    begin
      Inc(I);
      Continue;
    end;
    { two halves that belong together }
    if (C >= $D800) and (C <= $DBFF) and (I + 1 < T.Length) and (CharAt(T, I + 1) shr 10 = $DC00 shr 10) then
    begin
      Inc(I, 2);
      Continue;
    end;
    { all up to here at once }
    Text.AddChars(T, Start, I);
    Inc(I);
    Start := I;
    Text.AddChar(Ord('\'));
    case C of
      Ord('"'): Escape := '"';
      Ord('\'): Escape := '\';
      8: Escape := 'b';
      9: Escape := 't';
      10: Escape := 'n';
      12: Escape := 'f';
      13: Escape := 'r';
    else
      Escape := 'u';
    end;
    Text.AddChar(Ord(Escape));
    { half a character alone gets written as a number, so that the text is always right }
    if Escape = 'u' then
    begin
      Text.AddChar(Ord(kHex[C shr 12]));
      Text.AddChar(Ord(kHex[(C shr 8) and 15]));
      Text.AddChar(Ord(kHex[(C shr 4) and 15]));
      Text.AddChar(Ord(kHex[C and 15]));
    end;
  end;
  Text.AddChars(T, Start, T.Length);
  Text.AddChar(Ord('"'));
end;

{ a name for the message, found without running anything of the script }
function ConstructorName(V: TTagged): TTagged;
var
  F: TTagged;
begin
  if TypeOf(V) <> TInstanceType.JS_PROXY then
  begin
    F := DataProperty(V, Sym[yToStringTag]);
    if IsString(F) and (StringLength(F) > 0) then
      Exit(F);
    F := DataProperty(V, Str[sConstructor]);
    if IsReceiver(F) and IsJSFunction(F) then
    begin
      Result := FunctionName(F);
      if StringLength(Result) > 0 then
        Exit;
    end;
  end;
  Result := AsciiString('Object');
end;

{ an object within itself would never come to an end }
procedure TJsonWriter.CheckCircle(Key, Value: TTagged);
var
  First: PLevel;
  B: TStringBuilder;
  Count, I: LongInt;

  procedure AddKey(K: TTagged);
  begin
    if IsSmi(K) then
    begin
      B.AddAscii('index ');
      B.AddString(NumberToString(K));
    end
    else if StringLength(K) = 0 then
      B.AddAscii('<anonymous>')
    else
    begin
      B.AddAscii('property ''');
      B.AddString(K);
      B.AddAscii('''');
    end;
  end;

  procedure AddLine(Index: LongInt);
  var
    L: PLevel;
    J: LongInt;
  begin
    L := Innermost;
    { the levels are linked from the inside to the outside }
    for J := 1 to Count - 1 - Index do
      L := L.Previous;
    B.AddAscii(#10'    |     ');
    AddKey(L.Key);
    B.AddAscii(' -> object with constructor ''');
    B.AddString(ConstructorName(L.Value));
    B.AddAscii('''');
  end;

begin
  First := Innermost;
  Count := 1;
  while (First <> nil) and (First.Value <> Value) do
  begin
    First := First.Previous;
    Inc(Count);
  end;
  if First = nil then
    Exit;
  B.Init;
  B.AddAscii(#10'    --> starting at object with constructor ''');
  B.AddString(ConstructorName(Value));
  B.AddAscii('''');
  { not all of a long circle }
  I := 1;
  while (I < Count) and (I < 3) do
  begin
    AddLine(I);
    Inc(I);
  end;
  if Count > I + 1 then
  begin
    B.AddAscii(#10'    |     ...');
    I := Count - 1;
  end;
  while I < Count do
  begin
    AddLine(I);
    Inc(I);
  end;
  B.AddAscii(#10'    --- ');
  AddKey(Key);
  B.AddAscii(' closes the circle');
  ThrowTypeError(TMessageTemplate.kCircularStructure, B.Finish);
end;

procedure TJsonWriter.WriteArray(V, Key: TTagged);
var
  Level: TLevel;
  Length, I: LongWord;
  Count: Double;
begin
  CheckCircle(Key, V);
  Level.Previous := Innermost;
  Level.Key := Key;
  Level.Value := V;
  Innermost := @Level;
  Count := LengthOfArrayLike(V);
  { it could not be written into one text }
  if Count > High(LongInt) then
    ThrowRangeError(TMessageTemplate.kInvalidStringLength);
  Length := Trunc(Count);
  Text.AddChar(Ord('['));
  Inc(Depth);
  I := 0;
  while I < Length do
  begin
    if I > 0 then
      Text.AddChar(Ord(','));
    NewLine;
    { what has no JSON leaves a gap, but its place is kept }
    if not Write(GetElement(V, I), NumberFromUInt32(I), False, False) then
      Text.AddAscii('null');
    Inc(I);
  end;
  Dec(Depth);
  if Length > 0 then
    NewLine;
  Text.AddChar(Ord(']'));
  Innermost := Level.Previous;
end;

procedure TJsonWriter.WriteObject(V, Key: TTagged);
var
  Level: TLevel;
  List, Name: TTagged;
  I, Count: LongInt;
  IsFirst: Boolean;
  Items: PTagged;
begin
  CheckCircle(Key, V);
  Level.Previous := Innermost;
  Level.Key := Key;
  Level.Value := V;
  Innermost := @Level;
  Text.AddChar(Ord('{'));
  Inc(Depth);
  IsFirst := True;
  { only those that were asked for, in that order }
  if Keys <> 0 then
  begin
    Count := ArrayLength(Keys);
    List := JSObject(Keys).Elements;
  end
  else
  begin
    List := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kEnumerable]);
    Count := FixedArray(List).Length;
  end;
  Items := @FixedArray(List).Items;
  for I := 0 to Count - 1 do
  begin
    Name := Items[I];
    { numbers are kept as such in the list }
    if IsNumber(Name) then
      Name := NumberToString(Name);
    if Write(GetProperty(V, ToPropertyKey(Name), V), Name, True, IsFirst) then
      IsFirst := False;
  end;
  Dec(Depth);
  if not IsFirst then
    NewLine;
  Text.AddChar(Ord('}'));
  Innermost := Level.Previous;
end;

function TJsonWriter.Write(Value, Key: TTagged; IsProperty, IsFirst: Boolean): Boolean;
var
  F, Holder, Initial: TTagged;

  { only when it is certain that there is a value }
  procedure WriteKey;
  begin
    if not IsProperty then
      Exit;
    if not IsFirst then
      Text.AddChar(Ord(','));
    NewLine;
    WriteString(Key);
    Text.AddChar(Ord(':'));
    if Gap <> 0 then
      Text.AddChar(Ord(' '));
  end;

  procedure WriteText(V: TTagged);
  begin
    WriteKey;
    Text.AddString(V);
  end;

begin
  CheckStack;
  Initial := Value;
  { the object can say itself what is to be written }
  if IsReceiver(Value) or IsBigInt(Value) then
  begin
    F := GetV(Value, KeyOfName(Str[sToJSON]));
    if IsCallable(F) then
      Value := Call(F, Value, ToString(Key));
  end;
  { then the function has its turn }
  if Replacer <> 0 then
  begin
    if Innermost <> nil then
      Holder := Innermost.Value
    else
    begin
      Holder := NewPlainObject;
      CreateDataProperty(Holder, KeyOfName(EmptyString), Initial, TShouldThrow.kDontThrow);
    end;
    Value := Call(Replacer, Holder, ToString(Key), Value);
  end;

  { out of the object around it }
  if HasType(Value, TInstanceType.JS_PRIMITIVE_WRAPPER) then
  begin
    F := PJSPrimitiveWrapper(At(Value)).Value;
    if IsString(F) then
      Value := ToString(Value)
    else if IsNumber(F) then
      Value := ToNumber(Value)
    else if IsBoolean(F) or IsBigInt(F) then
      Value := F;
  end;
  Result := True;
  if IsNumber(Value) then
  begin
    if IsFinite(NumberValue(Value)) then
      WriteText(NumberToString(Value))
    else
      { JSON does not know NaN and Infinity }
      WriteText(Str[sNull]);
  end
  else if IsString(Value) then
  begin
    WriteKey;
    WriteString(Value);
  end
  else if IsBoolean(Value) or (Value = NullValue) then
    WriteText(POddball(At(Value)).ToString)
  else if IsBigInt(Value) then
    ThrowTypeError(TMessageTemplate.kBigIntSerializeJSON)
  { undefined, functions and symbols }
  else if not IsReceiver(Value) or IsCallable(Value) then
    Result := False
  else if TypeOf(Value) = TInstanceType.JS_RAW_JSON then
    WriteText(GetProperty(Value, Str[sRawJSON]))
  else
  begin
    WriteKey;
    if IsArray(Value) then
      WriteArray(Value, Key)
    else
      WriteObject(Value, Key);
  end;
end;

function StringifyJSON(Value, Replacer, Space: TTagged): TTagged;
var
  W: TJsonWriter;
begin
  W.Init(Replacer, Space);
  if W.Write(Value, EmptyString, False, True) then
    Result := W.Text.Finish
  else
    Result := UndefinedValue;
end;

function JSONStringify(const A: TArguments): TTagged;
begin
  Result := StringifyJSON(A[0], A[1], A[2]);
end;

{ --- text that is written as it is --- }

function JSONRawJSON(const A: TArguments): TTagged;
var
  P: TJsonParser;
  Text: TTagged;
begin
  Text := ToString(A[0]);
  P.Init(Text);
  P.CheckRaw;
  Result := NewJSObjectFromMap(Native(TNativeSlot.sRawJSONMap));
  CreateDataProperty(Result, KeyOfName(Str[sRawJSON]), Text, TShouldThrow.kDontThrow);
  { frozen, so that nobody can put anything there that is not JSON }
  SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
end;

function JSONIsRawJSON(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(HasType(A[0], TInstanceType.JS_RAW_JSON));
end;

procedure InstallJSON;
var
  V: TTagged;
begin
  V := NewPlainObject;
  InstallValue(Global, 'JSON', V);
  InstallFunction(V, 'parse', JSONParse, 2);
  InstallFunction(V, 'stringify', JSONStringify, 3);
  InstallFunction(V, 'rawJSON', JSONRawJSON, 1);
  InstallFunction(V, 'isRawJSON', JSONIsRawJSON, 1);
  InstallToStringTag(V, 'JSON');
  SetNative(TNativeSlot.sRawJSONMap, NewMap(TInstanceType.JS_RAW_JSON, kJSObjectHeaderSize, 1, NullValue));
end;

end.
