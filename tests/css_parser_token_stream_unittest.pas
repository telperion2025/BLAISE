{ css_parser_token_stream_unittest - after Chromium 150's third_party/blink/
  renderer/core/css/parser/css_parser_token_stream_test.cc. Copyright 2015-2016
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Left out: IsAttrTainted*, since what attr() gave is not marked yet. }
unit css_parser_token_stream_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, blink.string_view, blink.css_tokenizer;

type
  TTokens = array of TCSSParserToken;

  { Input is read up to the <, and then once more from the ^ }
  TRestartData = record
    Input, Restart, Ref: UnicodeString;
  end;

  TTestStream = record
    FStream: TCSSParserTokenStream;
    constructor Create(const Input: UnicodeString);
    procedure EnsureLookahead;
    function Peek: TCSSParserToken;
    function AtEnd: Boolean;
    function ConsumeTokens(const Expected: UnicodeString): Boolean;
    function Save: TCSSParserTokenStream.TState;
  end;

const
  { the upper row is the text, the lower one says where to go back and from
    where }
  kRestartData: array[0..17] of TRestartData = (
    (Input: 'x y z'; Restart: '^ <  '; Ref: 'x x y z'),
    (Input: 'x y z'; Restart: '  ^ <'; Ref: 'x y y z'),
    (Input: 'x y z'; Restart: '   ^<'; Ref: 'x y /**/ z'),
    (Input: 'x y z'; Restart: '^<   '; Ref: 'x/**/x y z'),
    (Input: 'x y z'; Restart: '^  <'; Ref: 'x y/**/x y z'),
    (Input: 'x y { a b c } z'; Restart: '  ^ <          '; Ref: 'x y y { a b c } z'),
    (Input: 'x y ( a b c ) z'; Restart: '  ^ <          '; Ref: 'x y y ( a b c ) z'),
    (Input: 'x y { a b c } z'; Restart: '  ^ <          '; Ref: 'x y y { a b c } z'),
    (Input: 'x y foo( a b c ) z'; Restart: '  ^ <          '; Ref: 'x y y foo( a b c ) z'),
    (Input: 'x y { a b c } z w'; Restart: '  ^           <  '; Ref: 'x y { a b c } y { a b c } z w'),
    (Input: 'x y { a b c } z w'; Restart: '  ^          <   '; Ref: 'x y { a b c }y { a b c } z w'),
    (Input: 'x y { a b c } z w'; Restart: '    ^         <   '; Ref: 'x y { a b c } { a b c } z w'),
    (Input: 'x y { a b c '; Restart: '  ^         <'; Ref: 'x y { a b c y { a b c '),
    (Input: 'x y { a b c } z'; Restart: '      ^   <    '; Ref: 'x y { a b a b c } z'),
    (Input: 'x y { a b c } z'; Restart: '     ^     <   '; Ref: 'x y { a b c a b c } z'),
    (Input: 'x y { a b c } z'; Restart: '     ^      <  '; Ref: 'x y { a b c /**/ a b c } z'),
    (Input: 'x y {([ a b c d'; Restart: '        ^   <  '; Ref: 'x y {([ a b a b c d'),
    (Input: 'x y {([ a b c d'; Restart: '        ^     <'; Ref: 'x y {([ a b c a b c d'));

{ the next token, or the end }
function ConsumeInTest(var Stream: TCSSParserTokenStream): PCSSParserToken;
begin
  Result := Stream.Consume;
end;

{ the token, and all spaces behind it }
function ConsumeIncludingWhitespaceInTest(var Stream: TCSSParserTokenStream): TCSSParserToken;
begin
  Result := Stream.ConsumeIncludingWhitespace;
end;

{ up to where the stream says that it ends, as text }
function GetUntilEndOfBlock(var Stream: TCSSParserTokenStream): UnicodeString;
var
  Sb: UnicodeString;
begin
  Sb := '';
  while not Stream.AtEnd do ConsumeInTest(Stream).Serialize(Sb);
  Result := Sb;
end;

{ nothing to read is the end, however often it is asked for }
procedure CSSParserTokenStreamTest_EmptyStream;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('');
  EXPECT_TRUE(ConsumeInTest(Stream).IsEOF);
  EXPECT_TRUE(Stream.Peek.IsEOF);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ looking does not take anything }
procedure CSSParserTokenStreamTest_PeekThenConsume;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('A');
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ it can be taken without looking first }
procedure CSSParserTokenStreamTest_ConsumeThenPeek;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('A');
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ a space is a token too }
procedure CSSParserTokenStreamTest_ConsumeMultipleTokens;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('A 1');
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kWhitespaceToken);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kNumberToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ looking twice gives the same, and then the quick ways can be used }
procedure CSSParserTokenStreamTest_UncheckedPeekAndConsumeAfterPeek;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('A');
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_TRUE(Stream.Consume.GetType = kIdentToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ asking for the end looks ahead as well }
procedure CSSParserTokenStreamTest_UncheckedPeekAndConsumeAfterAtEnd;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('A');
  EXPECT_FALSE(Stream.AtEnd);
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_TRUE(Stream.Consume.GetType = kIdentToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ all spaces together are one token }
procedure CSSParserTokenStreamTest_ConsumeWhitespace;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init(' '#9#10);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kWhitespaceToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ spaces behind it are taken with it }
procedure CSSParserTokenStreamTest_ConsumeIncludingWhitespace;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('A '#9#10);
  EXPECT_TRUE(ConsumeIncludingWhitespaceInTest(Stream).GetType = kIdentToken);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ a block that was not read to its end is skipped as a whole }
procedure CSSParserTokenStreamTest_BlockErrorRecoveryConsumesRestOfBlock;
var
  Stream: TCSSParserTokenStream; Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Stream.Init('{B }1');
  Guard.Enter(Stream);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_FALSE(Stream.AtEnd);
  { the rest of the block, with its end }
  Guard.Leave;
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kNumberToken);
end;

{ read to its end, it is no different }
procedure CSSParserTokenStreamTest_BlockErrorRecoveryOnSuccess;
var
  Stream: TCSSParserTokenStream; Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Stream.Init('{B }1');
  Guard.Enter(Stream);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kWhitespaceToken);
  EXPECT_TRUE(Stream.AtEnd);
  Guard.Leave;
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kNumberToken);
end;

{ where it is in the text does not change by looking }
procedure CSSParserTokenStreamTest_OffsetAfterPeek;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('ABC');
  EXPECT_EQ(0, Stream.Offset);
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_EQ(0, Stream.Offset);
end;

{ where it is after each token }
procedure CSSParserTokenStreamTest_OffsetAfterConsumes;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('ABC 1 {23 }');
  EXPECT_EQ(0, Stream.Offset);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_EQ(3, Stream.Offset);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kWhitespaceToken);
  EXPECT_EQ(4, Stream.Offset);
  EXPECT_TRUE(ConsumeIncludingWhitespaceInTest(Stream).GetType = kNumberToken);
  EXPECT_EQ(6, Stream.Offset);
end;

{ comments lie between the place it has reached and the token it has seen }
procedure CSSParserTokenStreamTest_LookAheadOffset;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('ABC/* *//* */1');
  Stream.EnsureLookAhead;
  EXPECT_EQ(0, Stream.Offset);
  EXPECT_EQ(0, Stream.LookAheadOffset);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  Stream.EnsureLookAhead;
  EXPECT_EQ(3, Stream.Offset);
  EXPECT_EQ(13, Stream.LookAheadOffset);
end;

{ goes on to a certain token, and does not move if it is there already }
procedure CSSParserTokenStreamTest_SkipUntilPeekedTypeOffset;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('a b c;d e f');
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_EQ(0, Stream.Offset);
  Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
  EXPECT_TRUE(Stream.Peek.GetType = kSemicolonToken);
  EXPECT_EQ(5, Stream.Offset);
  Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
  EXPECT_TRUE(Stream.Peek.GetType = kSemicolonToken);
  EXPECT_EQ(5, Stream.Offset);
end;

{ there is none, so it stops at the end of the text }
procedure CSSParserTokenStreamTest_SkipUntilPeekedTypeOffsetEndOfFile;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('a b c');
  EXPECT_TRUE(Stream.Peek.GetType = kIdentToken);
  EXPECT_EQ(0, Stream.Offset);
  Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
  EXPECT_TRUE(Stream.AtEnd);
  EXPECT_EQ(5, Stream.Offset);
  Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
  EXPECT_TRUE(Stream.AtEnd);
  EXPECT_EQ(5, Stream.Offset);
end;

{ within a block it does not go beyond the block }
procedure CSSParserTokenStreamTest_SkipUntilPeekedTypeOffsetEndOfBlock;
var
  Stream: TCSSParserTokenStream; Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Stream.Init('a { a b c } d ;');
  EXPECT_EQ(0, Stream.Offset);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kIdentToken);
  EXPECT_EQ(1, Stream.Offset);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kWhitespaceToken);
  EXPECT_TRUE(Stream.Peek.GetType = kLeftBraceToken);
  EXPECT_EQ(2, Stream.Offset);
  Guard.Enter(Stream);
  EXPECT_TRUE(Stream.Peek.GetType = kWhitespaceToken);
  EXPECT_EQ(3, Stream.Offset);
  Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
  EXPECT_TRUE(Stream.AtEnd);
  EXPECT_TRUE(Stream.Peek.GetType = kRightBraceToken);
  EXPECT_EQ(10, Stream.Offset);
  Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
  EXPECT_TRUE(Stream.AtEnd);
  EXPECT_TRUE(Stream.Peek.GetType = kRightBraceToken);
  EXPECT_EQ(10, Stream.Offset);
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kWhitespaceToken);
  EXPECT_EQ(11, Stream.Offset);
end;

{ blocks are skipped as a whole }
procedure CSSParserTokenStreamTest_SkipUntilPeekedTypeIsEmpty;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init('{23 }');
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
end;

{ for a while, a certain token counts as the end }
procedure CSSParserTokenStreamTest_Boundary;
var
  Stream: TCSSParserTokenStream; Boundary: TCSSParserTokenStream.TBoundary;
begin
  Stream.Init('foo:red;bar:blue;asdf');
  Boundary.Enter(Stream, kSemicolonToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
  { without the boundary it goes on }
  Boundary.Leave;
  EXPECT_FALSE(Stream.AtEnd);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kSemicolonToken);
  Boundary.Enter(Stream, kSemicolonToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
  Boundary.Leave;
  EXPECT_FALSE(Stream.AtEnd);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kSemicolonToken);
  EXPECT_EQ('asdf', ConsumeInTest(Stream).Value.ToString);
  EXPECT_TRUE(Stream.AtEnd);
end;

{ the nearest of several boundaries counts }
procedure CSSParserTokenStreamTest_MultipleBoundaries;
var
  Stream: TCSSParserTokenStream;
  BoundarySemicolon, BoundaryComma, BoundaryColon: TCSSParserTokenStream.TBoundary;
begin
  Stream.Init('a:b,c;d:,;e');
  BoundarySemicolon.Enter(Stream, kSemicolonToken);
  BoundaryComma.Enter(Stream, kCommaToken);
  BoundaryColon.Enter(Stream, kColonToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
  BoundaryColon.Leave;
  EXPECT_FALSE(Stream.AtEnd);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kColonToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
  BoundaryComma.Leave;
  EXPECT_FALSE(Stream.AtEnd);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kCommaToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
  BoundarySemicolon.Leave;
  EXPECT_FALSE(Stream.AtEnd);
  EXPECT_TRUE(ConsumeInTest(Stream).GetType = kSemicolonToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.AtEnd);
end;

{ a boundary behind another one has no effect }
procedure CSSParserTokenStreamTest_IneffectiveBoundary;
var
  Stream: TCSSParserTokenStream; BoundaryColon, BoundarySemicolon: TCSSParserTokenStream.TBoundary;
begin
  Stream.Init('a:b|');
  BoundaryColon.Enter(Stream, kColonToken);
  BoundarySemicolon.Enter(Stream, kSemicolonToken);
  Stream.SkipUntilPeekedTypeIs;
  EXPECT_TRUE(Stream.Peek.GetType = kColonToken);
  EXPECT_TRUE(Stream.AtEnd);
  BoundarySemicolon.Leave;
  EXPECT_TRUE(Stream.AtEnd);
  BoundaryColon.Leave;
  EXPECT_FALSE(Stream.AtEnd);
end;

{ a semicolon within brackets is no boundary }
procedure CSSParserTokenStreamTest_BoundaryBlockGuard;
var
  Stream: TCSSParserTokenStream; Boundary: TCSSParserTokenStream.TBoundary;
  Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Stream.Init('a[b;c]d;e');
  Boundary.Enter(Stream, kSemicolonToken);
  EXPECT_EQ('a', ConsumeInTest(Stream).Value.ToString);
  Guard.Enter(Stream);
  EXPECT_EQ('b;c', GetUntilEndOfBlock(Stream));
  Guard.Leave;
  EXPECT_EQ('d', GetUntilEndOfBlock(Stream));
  Boundary.Leave;
end;

{ the same for a block that can be gone back to }
procedure CSSParserTokenStreamTest_BoundaryRestoringBlockGuard;
var
  Stream: TCSSParserTokenStream; Boundary: TCSSParserTokenStream.TBoundary;
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream.Init('a[b;c]d;e');
  Boundary.Enter(Stream, kSemicolonToken);
  EXPECT_EQ('a', ConsumeInTest(Stream).Value.ToString);
  Stream.EnsureLookAhead;
  Guard.Enter(Stream);
  EXPECT_EQ('b;c', GetUntilEndOfBlock(Stream));
  EXPECT_TRUE(Guard.Release);
  Guard.Leave;
  EXPECT_EQ('d', GetUntilEndOfBlock(Stream));
  Boundary.Leave;
end;

{ it goes back, although nothing has been looked at since }
procedure CSSParserTokenStreamTest_SavePointRestoreWithoutLookahead;
var
  Stream: TCSSParserTokenStream; Savepoint: TCSSParserSavePoint;
begin
  Stream.Init('a b c');
  Stream.EnsureLookAhead;
  Savepoint.Enter(Stream);
  Stream.Peek;
  Stream.Consume;
  Stream.EnsureLookAhead;
  Stream.Peek;
  Stream.Consume;
  EXPECT_FALSE(Stream.HasLookAhead);
  Savepoint.Leave;
  Savepoint.Leave;
  EXPECT_EQ('a', Stream.Peek.Value.ToString);
end;

procedure Add(var Tokens: TTokens; const Token: TCSSParserToken);
begin
  SetLength(Tokens, Length(Tokens) + 1);
  Tokens[High(Tokens)] := Token;
end;

{ what the tokenizer alone makes of the text }
function TokenizeAll(var Tokenizer: TCSSTokenizer): TTokens;
var
  Token: TCSSParserToken;
begin
  Result := nil;
  repeat
    Token := Tokenizer.TokenizeSingle;
    if Token.GetType = kEOFToken then Exit;
    Add(Result, Token);
  until False;
end;

{ all tokens of the stream; when it comes to RestartOffset, it goes back to
  RestartTarget once }
procedure TokenizeInto(var Stream: TCSSParserTokenStream; RestartTarget, RestartOffset: LongInt; var Tokens: TTokens);
var
  SavedState: TCSSParserTokenStream.TState;
  IsSaved: Boolean;
  Guard: TCSSParserTokenStream.TBlockGuard;
begin
  IsSaved := False;
  SavedState := 0;
  repeat
    Stream.EnsureLookAhead;
    if RestartTarget = Stream.Offset then
    begin
      SavedState := Stream.Save;
      IsSaved := True;
    end;
    if IsSaved and (RestartOffset = Stream.Offset) then
    begin
      Stream.Restore(SavedState);
      IsSaved := False;
      { once }
      RestartTarget := MaxInt;
      Continue;
    end;
    if Stream.AtEnd then Exit;
    if Stream.Peek.GetBlockType = kBlockStart then
    begin
      Add(Tokens, Stream.Peek^);
      Guard.Enter(Stream);
      TokenizeInto(Stream, RestartTarget, RestartOffset, Tokens);
      { the end of the block, unless the text ended before }
      if Stream.Peek.GetType <> kEOFToken then Add(Tokens, Stream.Peek^);
      Guard.Leave;
    end
    else
      Add(Tokens, Stream.Consume^);
  until False;
end;

{ the same number, and one by one the same }
procedure ExpectTokens(const Wanted, Got: TTokens);
var
  I: LongInt;
begin
  EXPECT_EQ(Length(Wanted), Length(Got));
  for I := 0 to High(Wanted) do
    if I <= High(Got) then EXPECT_TRUE(Wanted[I] = Got[I]);
end;

{ going back must give what a text with the repetition would give }
procedure Restart(const Param: TRestartData; WithBoundary: Boolean);
var
  Tokenizer: TCSSTokenizer;
  Stream: TCSSParserTokenStream;
  Boundary: TCSSParserTokenStream.TBoundary;
  Tokens: TTokens;
begin
  Tokenizer.Init(Param.Ref);
  Stream.Init(Param.Input);
  { a boundary that is not in the text changes nothing }
  if WithBoundary then Boundary.Enter(Stream, kSemicolonToken);
  Tokens := nil;
  TokenizeInto(Stream, Pos('^', Param.Restart) - 1, Pos('<', Param.Restart) - 1, Tokens);
  ExpectTokens(TokenizeAll(Tokenizer), Tokens);
end;

procedure RestartTest_All;
var
  I: LongInt;
begin
  for I := 0 to High(kRestartData) do Restart(kRestartData[I], False);
end;

{ the same with a boundary }
procedure BoundaryRestartTest_All;
var
  I: LongInt;
begin
  for I := 0 to High(kRestartData) do Restart(kRestartData[I], True);
end;

{ back to where it is }
procedure NullRestartTest_All;
var
  I, J: LongInt;
  Tokenizer: TCSSTokenizer;
  Stream: TCSSParserTokenStream;
  Tokens: TTokens;
begin
  for I := 0 to High(kRestartData) do
    for J := 0 to Length(kRestartData[I].Input) do
    begin
      Tokenizer.Init(kRestartData[I].Input);
      Stream.Init(kRestartData[I].Input);
      Tokens := nil;
      TokenizeInto(Stream, J, J, Tokens);
      ExpectTokens(TokenizeAll(Tokenizer), Tokens);
    end;
end;

constructor TTestStream.Create(const Input: UnicodeString);
begin
  FStream.Init(Input);
  FStream.EnsureLookAhead;
end;

procedure TTestStream.EnsureLookahead;
begin
  FStream.EnsureLookAhead;
end;

function TTestStream.Peek: TCSSParserToken;
begin
  Result := FStream.Peek^;
end;

function TTestStream.AtEnd: Boolean;
begin
  Result := FStream.AtEnd;
end;

{ are these the next tokens? }
function TTestStream.ConsumeTokens(const Expected: UnicodeString): Boolean;
var
  Tokenizer: TCSSTokenizer; ExpectedToken: TCSSParserToken;
begin
  Tokenizer.Init(Expected);
  while True do
  begin
    ExpectedToken := Tokenizer.TokenizeSingle;
    if ExpectedToken.GetType = kEOFToken then Break;
    if FStream.Peek^ <> ExpectedToken then Exit(False);
    FStream.Consume;
  end;
  Result := True;
end;

{ only what has been looked at can be saved }
function TTestStream.Save: TCSSParserTokenStream.TState;
begin
  FStream.EnsureLookAhead;
  Result := FStream.Save;
end;

{ from anywhere in the block it goes back to the bracket }
procedure RestoringBlockGuardTest_Restore;
var
  Stream: TTestStream; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a b c (d e f) g h i');
  EXPECT_TRUE(Stream.ConsumeTokens('a b c '));
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('d'));
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('d e'));
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('d e '));
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('d e f'));
  EXPECT_TRUE(Stream.AtEnd);
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
end;

{ a block in a block: each goes back to its own bracket }
procedure RestoringBlockGuardTest_NestedRestore;
var
  Stream: TTestStream; OuterGuard, InnerGuard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a b [c (d e f) g] h i');
  EXPECT_TRUE(Stream.ConsumeTokens('a b '));
  Stream.EnsureLookahead;
  OuterGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('c '));
  Stream.EnsureLookahead;
  InnerGuard.Enter(Stream.FStream);
  InnerGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  OuterGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftBracketToken);
  Stream.EnsureLookahead;
  OuterGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('c '));
  Stream.EnsureLookahead;
  InnerGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('d '));
  InnerGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  OuterGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftBracketToken);
  Stream.EnsureLookahead;
  OuterGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('c '));
  Stream.EnsureLookahead;
  InnerGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('d e f'));
  InnerGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  OuterGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftBracketToken);
end;

{ only at the end of the block can it be decided to stay }
procedure RestoringBlockGuardTest_Release;
var
  Stream: TTestStream; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a b c (d e f) g h i');
  EXPECT_TRUE(Stream.ConsumeTokens('a b c '));
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens('d');
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens(' e ');
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens('f');
  { it was not decided, so it goes back }
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens('d');
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens(' e ');
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens('f');
  EXPECT_TRUE(Guard.Release);
  Guard.Leave;
  EXPECT_TRUE(Stream.ConsumeTokens(' g h i'));
end;

{ the end of the text ends the block too }
procedure RestoringBlockGuardTest_ReleaseEOF;
var
  Stream: TTestStream; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a b c (d e f');
  EXPECT_TRUE(Stream.ConsumeTokens('a b c '));
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_FALSE(Guard.Release);
  Stream.ConsumeTokens('d e f');
  EXPECT_TRUE(Guard.Release);
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.IsEOF);
end;

{ the inner one stays, but the outer one still goes back }
procedure RestoringBlockGuardTest_NestedRelease;
var
  Stream: TTestStream; OuterGuard, InnerGuard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a b [c (d e f) g] h i');
  EXPECT_TRUE(Stream.ConsumeTokens('a b '));
  Stream.EnsureLookahead;
  OuterGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('c '));
  EXPECT_FALSE(OuterGuard.Release);
  Stream.EnsureLookahead;
  InnerGuard.Enter(Stream.FStream);
  EXPECT_FALSE(InnerGuard.Release);
  EXPECT_TRUE(Stream.ConsumeTokens('d e f'));
  EXPECT_TRUE(InnerGuard.Release);
  InnerGuard.Leave;
  EXPECT_TRUE(Stream.ConsumeTokens(' g'));
  OuterGuard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftBracketToken);
  Stream.EnsureLookahead;
  OuterGuard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('c '));
  EXPECT_FALSE(OuterGuard.Release);
  Stream.EnsureLookahead;
  InnerGuard.Enter(Stream.FStream);
  EXPECT_FALSE(InnerGuard.Release);
  EXPECT_TRUE(Stream.ConsumeTokens('d e f'));
  EXPECT_TRUE(InnerGuard.Release);
  InnerGuard.Leave;
  { the inner end is not the outer one }
  EXPECT_FALSE(OuterGuard.Release);
  EXPECT_TRUE(Stream.ConsumeTokens(' g'));
  EXPECT_TRUE(OuterGuard.Release);
  OuterGuard.Leave;
  EXPECT_TRUE(Stream.ConsumeTokens(' h i'));
end;

{ it can go on without leaving the guard first }
procedure RestoringBlockGuardTest_ReleaseImmediate;
var
  Stream: TTestStream; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a b (c d) e');
  EXPECT_TRUE(Stream.ConsumeTokens('a b '));
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_FALSE(Guard.Release);
  EXPECT_TRUE(Stream.ConsumeTokens('c d'));
  EXPECT_TRUE(Guard.Release);
  EXPECT_TRUE(Stream.Peek.GetType = kWhitespaceToken);
  EXPECT_TRUE(Stream.ConsumeTokens(' e'));
  EXPECT_TRUE(Stream.Peek.IsEOF);
end;

{ going back must not leave a bracket open that is not }
procedure RestoringBlockGuardTest_BlockStack;
var
  Stream: TTestStream; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Stream := TTestStream.Create('a (b c) d) e');
  EXPECT_TRUE(Stream.ConsumeTokens('a '));
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('b c'));
  EXPECT_TRUE(Guard.Release);
  Guard.Leave;
  EXPECT_TRUE(Stream.ConsumeTokens(' d'));
  { one too many, which belongs to nothing }
  EXPECT_TRUE(Stream.Peek.GetType = kRightParenthesisToken);
  EXPECT_TRUE(Stream.Peek.GetBlockType = kNotBlock);
end;

{ going back within a boundary keeps the boundary }
procedure RestoringBlockGuardTest_RestoreDuringBoundary;
var
  Stream: TTestStream; Boundary: TCSSParserTokenStream.TBoundary;
  Guard: TCSSParserTokenStream.TRestoringBlockGuard; BlockGuard: TCSSParserTokenStream.TBlockGuard;
begin
  Stream := TTestStream.Create('a (b c ; d e) f; g h');
  EXPECT_TRUE(Stream.ConsumeTokens('a '));
  Boundary.Enter(Stream.FStream, kSemicolonToken);
  Stream.EnsureLookahead;
  Guard.Enter(Stream.FStream);
  EXPECT_TRUE(Stream.ConsumeTokens('b c ; d'));
  Guard.Leave;
  EXPECT_TRUE(Stream.Peek.GetType = kLeftParenthesisToken);
  BlockGuard.Enter(Stream.FStream);
  BlockGuard.Leave;
  EXPECT_TRUE(Stream.ConsumeTokens(' f'));
  EXPECT_TRUE(Stream.AtEnd);
end;

procedure RegisterTests;
begin
  TEST('CSSParserTokenStreamTest', 'EmptyStream', CSSParserTokenStreamTest_EmptyStream);
  TEST('CSSParserTokenStreamTest', 'PeekThenConsume', CSSParserTokenStreamTest_PeekThenConsume);
  TEST('CSSParserTokenStreamTest', 'ConsumeThenPeek', CSSParserTokenStreamTest_ConsumeThenPeek);
  TEST('CSSParserTokenStreamTest', 'ConsumeMultipleTokens', CSSParserTokenStreamTest_ConsumeMultipleTokens);
  TEST('CSSParserTokenStreamTest', 'UncheckedPeekAndConsumeAfterPeek',
    CSSParserTokenStreamTest_UncheckedPeekAndConsumeAfterPeek);
  TEST('CSSParserTokenStreamTest', 'UncheckedPeekAndConsumeAfterAtEnd',
    CSSParserTokenStreamTest_UncheckedPeekAndConsumeAfterAtEnd);
  TEST('CSSParserTokenStreamTest', 'ConsumeWhitespace', CSSParserTokenStreamTest_ConsumeWhitespace);
  TEST('CSSParserTokenStreamTest', 'ConsumeIncludingWhitespace', CSSParserTokenStreamTest_ConsumeIncludingWhitespace);
  TEST('CSSParserTokenStreamTest', 'BlockErrorRecoveryConsumesRestOfBlock',
    CSSParserTokenStreamTest_BlockErrorRecoveryConsumesRestOfBlock);
  TEST('CSSParserTokenStreamTest', 'BlockErrorRecoveryOnSuccess', CSSParserTokenStreamTest_BlockErrorRecoveryOnSuccess);
  TEST('CSSParserTokenStreamTest', 'OffsetAfterPeek', CSSParserTokenStreamTest_OffsetAfterPeek);
  TEST('CSSParserTokenStreamTest', 'OffsetAfterConsumes', CSSParserTokenStreamTest_OffsetAfterConsumes);
  TEST('CSSParserTokenStreamTest', 'LookAheadOffset', CSSParserTokenStreamTest_LookAheadOffset);
  TEST('CSSParserTokenStreamTest', 'SkipUntilPeekedTypeOffset', CSSParserTokenStreamTest_SkipUntilPeekedTypeOffset);
  TEST('CSSParserTokenStreamTest', 'SkipUntilPeekedTypeOffsetEndOfFile',
    CSSParserTokenStreamTest_SkipUntilPeekedTypeOffsetEndOfFile);
  TEST('CSSParserTokenStreamTest', 'SkipUntilPeekedTypeOffsetEndOfBlock',
    CSSParserTokenStreamTest_SkipUntilPeekedTypeOffsetEndOfBlock);
  TEST('CSSParserTokenStreamTest', 'SkipUntilPeekedTypeIsEmpty', CSSParserTokenStreamTest_SkipUntilPeekedTypeIsEmpty);
  TEST('CSSParserTokenStreamTest', 'Boundary', CSSParserTokenStreamTest_Boundary);
  TEST('CSSParserTokenStreamTest', 'MultipleBoundaries', CSSParserTokenStreamTest_MultipleBoundaries);
  TEST('CSSParserTokenStreamTest', 'IneffectiveBoundary', CSSParserTokenStreamTest_IneffectiveBoundary);
  TEST('CSSParserTokenStreamTest', 'BoundaryBlockGuard', CSSParserTokenStreamTest_BoundaryBlockGuard);
  TEST('CSSParserTokenStreamTest', 'BoundaryRestoringBlockGuard', CSSParserTokenStreamTest_BoundaryRestoringBlockGuard);
  TEST('CSSParserTokenStreamTest', 'SavePointRestoreWithoutLookahead',
    CSSParserTokenStreamTest_SavePointRestoreWithoutLookahead);
  TEST('RestartTest', 'All', RestartTest_All);
  TEST('BoundaryRestartTest', 'All', BoundaryRestartTest_All);
  TEST('NullRestartTest', 'All', NullRestartTest_All);
  TEST('RestoringBlockGuardTest', 'Restore', RestoringBlockGuardTest_Restore);
  TEST('RestoringBlockGuardTest', 'NestedRestore', RestoringBlockGuardTest_NestedRestore);
  TEST('RestoringBlockGuardTest', 'Release', RestoringBlockGuardTest_Release);
  TEST('RestoringBlockGuardTest', 'ReleaseEOF', RestoringBlockGuardTest_ReleaseEOF);
  TEST('RestoringBlockGuardTest', 'NestedRelease', RestoringBlockGuardTest_NestedRelease);
  TEST('RestoringBlockGuardTest', 'ReleaseImmediate', RestoringBlockGuardTest_ReleaseImmediate);
  TEST('RestoringBlockGuardTest', 'BlockStack', RestoringBlockGuardTest_BlockStack);
  TEST('RestoringBlockGuardTest', 'RestoreDuringBoundary', RestoringBlockGuardTest_RestoreDuringBoundary);
end;

end.
