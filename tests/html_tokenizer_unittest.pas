{ html_tokenizer_unittest - tests of blink.segmented_string,
  blink.html_entity_parser and blink.html_tokenizer. Ported from
  platform/text/segmented_string_test.cc, core/html/parser/
  html_entity_parser_test.cc and html_tokenizer_test.cc of Blink, Chromium
  150.0.7871.323. Copyright (C) 2013 Google Inc. and 2015 The Chromium Authors;
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Own tests are at the end: InPieces and Entities. }
unit html_tokenizer_unittest;

{$mode delphi}{$H+}
{$warn 5089 off}{$warn 5090 off}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.segmented_string, blink.html_entity_parser, blink.html_tokenizer, blink.literal_buffer,
  blink.qualified_name;

{ copies must see the same character as the original }
procedure CheckCurrent(const Original: TSegmentedString; const Text: UnicodeString);
var Copied, Assigned: TSegmentedString;
begin
  Copied := Original;
  Assigned.Clear;
  Assigned := Original;
  EXPECT_EQ(Text, Original.ToString);
  EXPECT_EQ(Ord(Text[1]), Ord(Original.CurrentChar));
  EXPECT_EQ(Ord(Text[1]), Ord(Copied.CurrentChar));
  EXPECT_EQ(Ord(Text[1]), Ord(Assigned.CurrentChar));
end;

{ what a script writes is put before what has not been read yet }
procedure CurrentChar;
var Original: TSegmentedString;
begin
  Original := TSegmentedString.Create('cde');
  CheckCurrent(Original, 'cde');
  Original.Push('b');
  CheckCurrent(Original, 'bcde');
  Original.Push('a');
  CheckCurrent(Original, 'abcde');
  Original.Advance;
  CheckCurrent(Original, 'bcde');
end;

{ a text in three pieces }
function Three(const A, B, C: UnicodeString): TSegmentedString;
begin
  Result := TSegmentedString.Create(A);
  Result.Append(TSegmentedString.Create(B));
  Result.Append(TSegmentedString.Create(C));
end;

{ pieces that are put in front of others }
procedure Prepend;
var S: TSegmentedString;
begin
  S := Three('4', '5', '6');
  S.Prepend(Three('1', '2', '3'), kUnconsume);
  EXPECT_EQ(UnicodeString('123456'), S.ToString);
end;

{ counts what was read, across pieces }
procedure AdvanceSubstringConsumesCharacters;
var S: TSegmentedString; I: LongInt;
begin
  S := Three('1', '2', '3');
  for I := 0 to 3 do
  begin
    EXPECT_EQ(I, S.NumberOfCharactersConsumed);
    if I < 3 then S.Advance;
  end;
end;

{ how much is left, how much was read, and in which line and column }
procedure CheckPlace(const S: TSegmentedString; Len, Consumed, Column, Line: SizeInt; C: WideChar);
begin
  EXPECT_EQ(Len, S.Length);
  EXPECT_EQ(Consumed, S.NumberOfCharactersConsumed);
  EXPECT_EQ(Column, S.CurrentColumn);
  EXPECT_EQ(Line, S.CurrentLine);
  EXPECT_EQ(Ord(C), Ord(S.CurrentChar));
end;

{ several characters at once }
procedure AdvanceCurrentString;
var S: TSegmentedString;
begin
  S := TSegmentedString.Create('0123456789');
  S.Advance(4, 0, 4);
  CheckPlace(S, 6, 4, 4, 0, '4');
end;

{ beyond the end of a piece }
procedure AdvanceThroughMultipleStrings;
var S: TSegmentedString;
begin
  S := Three('a', 'b', 'c');
  S.Advance(2, 0, 0);
  CheckPlace(S, 1, 2, 0, 0, 'c');
end;

{ with a line end among them }
procedure AdvanceThroughNextString;
var S: TSegmentedString;
begin
  S := TSegmentedString.Create('0123456789');
  S.Append(TSegmentedString.Create(#10'abcdefg'));
  S.Advance;
  S.Advance(11, 1, 2);
  CheckPlace(S, 6, 12, 2, 1, 'b');
end;

{ more could follow, so nothing is taken yet }
procedure ConsumeHTMLEntityIncomplete;
var Source: TSegmentedString; Entity: TDecodedHTMLEntity; NotEnough: Boolean;
begin
  Source := TSegmentedString.Create('am');
  EXPECT_FALSE(ConsumeHTMLEntity(Source, Entity, NotEnough));
  EXPECT_TRUE(NotEnough);
  EXPECT_EQ(UnicodeString('am'), Source.ToString);
end;

function NewTokenizer: THTMLTokenizer;
var Options: THTMLParserOptions;
begin
  Options.ScriptingFlag := False;
  Result := THTMLTokenizer.Create(Options);
end;

{ the text stops between the name and its attribute }
procedure ZeroOffsetAttributeNameRange;
var Tokenizer: THTMLTokenizer; Input: TSegmentedString;
begin
  Tokenizer := NewTokenizer;
  Input := TSegmentedString.Create('<script ');
  EXPECT_TRUE(Tokenizer.NextToken(Input) = nil);
  Input := TSegmentedString.Create('type=''javascript''');
  EXPECT_TRUE(Tokenizer.NextToken(Input) = nil);
  Tokenizer.Free;
end;

{ a question mark with a name }
procedure ProcessingInstruction;
var Tokenizer: THTMLTokenizer; Input: TSegmentedString; Token: THTMLToken;
begin
  Tokenizer := NewTokenizer;
  Input := TSegmentedString.Create('<?target data?>');
  Token := Tokenizer.NextToken(Input);
  EXPECT_TRUE(Token.TokenType = kProcessingInstruction);
  EXPECT_EQ(UnicodeString('target'), Token.ProcessingInstructionTarget^.AsString);
  EXPECT_EQ(UnicodeString('data'), Token.Data^.AsString);
  Tokenizer.Free;
end;

{ did the text have a character that was written as a name? }
procedure CheckHasEntity(const Text: UnicodeString; Wanted: Boolean);
var Tokenizer: THTMLTokenizer; Input: TSegmentedString; Token: THTMLToken;
begin
  Tokenizer := NewTokenizer;
  Input := TSegmentedString.Create(Text);
  Token := Tokenizer.NextToken(Input);
  EXPECT_TRUE(Token.TokenType = kCharacter);
  EXPECT_EQ(Wanted, Token.HasEntity);
  Tokenizer.Free;
end;

procedure HasEntity;
begin
  CheckHasEntity('a<', False);
  CheckHasEntity('&amp;<', True);
  CheckHasEntity('&auml;<', True);
end;

{ --- own tests --- }

{ all tokens of the text, given in pieces of that length }
function Tokens(const Text: UnicodeString; Piece: LongInt): UnicodeString;
const
  kKinds: array[THTMLTokenType] of WideChar = ('?', 'D', 'S', 'E', 'C', 'T', 'F', 'P');
var Tokenizer: THTMLTokenizer; Input: TSegmentedString; Token: THTMLToken; At, I: LongInt; Last: WideChar;
begin
  Result := '';
  Last := '?';
  Tokenizer := NewTokenizer;
  Input.Clear;
  At := 1;
  while True do
  begin
    Token := Tokenizer.NextToken(Input);
    { it needs more text }
    if Token = nil then
    begin
      if At > Length(Text) + 1 then Break;
      if At <= Length(Text) then Input.Append(TSegmentedString.Create(Copy(Text, At, Piece)))
      else
      begin
        { an end is marked, after which nothing comes }
        Input.Append(TSegmentedString.Create(#0));
        Input.Close;
      end;
      Inc(At, Piece);
      if (At > Length(Text) + 1) and not Input.IsClosed then At := Length(Text) + 1;
      Continue;
    end;
    { pieces of text are one text }
    if (Token.TokenType <> kCharacter) or (Last <> 'T') then
      Result := Result + '|' + kKinds[Token.TokenType] + ':';
    Last := kKinds[Token.TokenType];
    if Token.TokenType = kProcessingInstruction then
      Result := Result + Token.ProcessingInstructionTarget^.AsString + ',';
    Result := Result + Token.Data^.AsString;
    for I := 0 to Token.AttributeCount - 1 do
      Result := Result + ' ' + Token.Attributes[I]^.Name.AsString + '=' + Token.Attributes[I]^.Value.AsString;
    if Token.TokenType = kDOCTYPE then
      Result := Result + ' ' + Token.PublicIdentifier + ',' + Token.SystemIdentifier;
    if Token.TokenType = kStartTag then
    begin
      { it depends on the element how the text after it is read, for example in
        a script }
      if Token.SelfClosing then Result := Result + '/';
      Tokenizer.UpdateStateFor(LookupHTMLTag(Token.Data^.AsAtomicString));
    end;
    if Token.TokenType = kEndOfFile then Break;
    Tokenizer.ClearToken;
  end;
  Tokenizer.Free;
end;

{ however the text is cut, the tokens must be the same }
procedure InPieces;
const
  kText = '<!DOCTYPE html PUBLIC "-//x" ''sys''><P CLASS="a&amp;b" id=x hidden>One'#13#10'two &lt; &notit; &#x41;' +
    '&#128;</p ><br/><title>a<b></titl></TITLE><!-- c -- d --!><script>if (a<b) "<!--<script></script>"</script>' +
    '<?pi some data?><a href=''?x=1&copy=2&copy;''>&Afr;</a><style></style x></style><!bogus></#>&ampx';
  kWanted = '|D:html -//x,sys|S:p class=a&b id=x hidden=|T:One'#10'two < '#$00AC'it; A'#$20AC + '|E:p|S:br/' +
    '|S:title|T:a<b></titl>|E:title|C: c -- d |S:script|T:if (a<b) "<!--<script></script>"|E:script' +
    '|P:pi,some data|S:a href=?x=1&copy=2'#$00A9 + '|T:'#$D835#$DD04 +
    '|E:a|S:style|E:style x=|E:style|C:bogus|C:#|T:&x|F:';
var Piece: LongInt;
begin
  for Piece := 1 to 9 do
    EXPECT_EQ(UnicodeString(kWanted), Tokens(kText, Piece));
  EXPECT_EQ(UnicodeString(kWanted), Tokens(kText, 1000));
end;

{ names of characters; one of them stands for two }
procedure Entities;
var Entity: TDecodedHTMLEntity;
begin
  EXPECT_TRUE(DecodeNamedEntity('amp', Entity));
  EXPECT_EQ(Ord('&'), Ord(Entity.Data[0]));
  EXPECT_TRUE(DecodeNamedEntity('zwnj', Entity));
  EXPECT_EQ($200C, Ord(Entity.Data[0]));
  EXPECT_TRUE(DecodeNamedEntity('acE', Entity));
  EXPECT_EQ(2, Entity.Length);
  EXPECT_FALSE(DecodeNamedEntity('nothing', Entity));
end;

procedure RegisterTests;
begin
  TEST('SegmentedStringTest', 'CurrentChar', CurrentChar);
  TEST('SegmentedStringTest', 'Prepend', Prepend);
  TEST('SegmentedStringTest', 'AdvanceSubstringConsumesCharacters', AdvanceSubstringConsumesCharacters);
  TEST('SegmentedStringTest', 'AdvanceCurrentString', AdvanceCurrentString);
  TEST('SegmentedStringTest', 'AdvanceThroughMultipleStrings', AdvanceThroughMultipleStrings);
  TEST('SegmentedStringTest', 'AdvanceThroughNextString', AdvanceThroughNextString);
  TEST('HTMLEntityParserTest', 'ConsumeHTMLEntityIncomplete', ConsumeHTMLEntityIncomplete);
  TEST('HTMLTokenizerTest', 'ZeroOffsetAttributeNameRange', ZeroOffsetAttributeNameRange);
  TEST('HTMLTokenizerTest', 'ProcessingInstruction', ProcessingInstruction);
  TEST('HTMLTokenizerTest', 'HasEntity', HasEntity);
  TEST('HTMLTokenizerTest', 'InPieces', InPieces);
  TEST('HTMLTokenizerTest', 'Entities', Entities);
end;

end.
