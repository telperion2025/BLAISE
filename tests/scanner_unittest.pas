{ scanner_unittest - after Chromium 150's v8/test/unittests/parser/scanner-unittest.cc and the tests of tokens and of
  the scanner in parsing-unittest.cc. Copyright 2018 the V8 project authors. Those of numbers, escape sequences and
  comments are written for BLAISE. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  Not here: tests of the kinds of streams, which are not there. }
unit scanner_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.ast_value_factory, v8.message_template, v8.regexp_flags, v8.scanner, v8.token, v8.zone;

type
  TTokens = array of TToken;

{ all of them, with kEos }
function TokensOf(const Text: UnicodeString; IsModule: Boolean = False): TTokens;
var
  Scanner: TScanner;
begin
  Result := nil;
  Scanner := TScanner.Create(Text, IsModule);
  Scanner.Initialize;
  repeat
    Result := Concat(Result, [Scanner.Next]);
  until (Scanner.Current.Token = TToken.kEos) or (Scanner.Current.Token = TToken.kIllegal);
  Scanner.Free;
end;

{ as a text that can be compared }
function Names(const Tokens: TTokens): string;
var
  Token: TToken;
  Name: string;
begin
  Result := '';
  for Token in Tokens do
  begin
    Name := '';
    Str(Token, Name);
    Result := Result + Name + ' ';
  end;
end;

procedure Expect(const Text: UnicodeString; const Expected: string; IsModule: Boolean = False);
begin
  EXPECT_EQ(Expected, Trim(Names(TokensOf(Text, IsModule))));
end;

{ the scanner can go back to a place, and must then find the same again }
procedure Bookmarks;
const
  kText = 'function foo() { var x = 2 * a() + b; }';
var
  Tokens: TTokens;
  Scanner: TScanner;
  Place, I, Start: LongInt;
  IsRight: Boolean;
begin
  Tokens := TokensOf(kText);
  { with each token as the place to come back to }
  for Place := 0 to High(Tokens) do
  begin
    Scanner := TScanner.Create(kText);
    Scanner.Initialize;
    Start := 0;
    IsRight := True;
    for I := 0 to High(Tokens) do
      { a few tokens further }
      if I < Place + 10 then
      begin
        if I = Place then
          Start := Scanner.Following.Location.Start;
        IsRight := IsRight and (Tokens[I] = Scanner.Next);
      end;
    { back to it }
    Scanner.SeekNext(Start);
    for I := Place to High(Tokens) do
      IsRight := IsRight and (Tokens[I] = Scanner.Next);
    EXPECT_TRUE(IsRight, IntToStr(Place));
    Scanner.Free;
  end;
end;

{ signs that look like the beginning of a comment, and one that is one }
procedure AllThePushbacks;
begin
  Expect('<-x', 'kLessThan kSub kIdentifier kEos');
  Expect('<!x', 'kLessThan kNot kIdentifier kEos');
  Expect('<!-x', 'kLessThan kNot kSub kIdentifier kEos');
  Expect('<!-- xx -->'#10'x', 'kIdentifier kEos');
end;

{ how far the scanner can look ahead without moving }
procedure PeekAheadAhead;
var
  Text: UnicodeString;
  Tokens: TTokens;
  Scanner: TScanner;
begin
  for Text in TArray<UnicodeString>.Create('await using a = 2;', 'await using + 5;') do
  begin
    Tokens := TokensOf(Text);
    Scanner := TScanner.Create(Text);
    Scanner.Initialize;
    Scanner.SeekNext(0);
    EXPECT_TRUE(Tokens[0] = Scanner.Next, 'next');
    EXPECT_TRUE(Tokens[1] = Scanner.Following.Token, 'peek');
    EXPECT_TRUE(Tokens[2] = Scanner.PeekAhead, 'one more');
    EXPECT_TRUE(Tokens[3] = Scanner.PeekAheadAhead, 'two more');
    { looking has not moved it }
    EXPECT_TRUE(Tokens[1] = Scanner.Next, 'going on');
    EXPECT_TRUE(Tokens[2] = Scanner.Next, 'going on');
    EXPECT_TRUE(Tokens[3] = Scanner.Next, 'going on');
    EXPECT_TRUE(Tokens[4] = Scanner.Next, 'going on');
    Scanner.Free;
  end;
end;

{ which tokens belong to which kind }
procedure KindsOfTokens;
type
  TIs = function(Token: TToken): Boolean;

  { all tokens for which the function says yes }
  procedure Check(Is_: TIs; const Expected: string);
  var
    Token: TToken;
    Found: TTokens;
  begin
    Found := nil;
    for Token := Low(TToken) to High(TToken) do
      if Is_(Token) then
        Found := Concat(Found, [Token]);
    EXPECT_EQ(Expected, Trim(Names(Found)));
  end;

const
  { names, or words that may be names in some places }
  kNames = 'kIdentifier kGet kSet kUsing kOf kAccessor kAsync kAwait kYield kLet kStatic kFutureStrictReservedWord ' +
    'kEscapedStrictReservedWord';
  kAssign = 'kAssignNullish kAssignOr kAssignAnd kAssignBitOr kAssignBitXor kAssignBitAnd kAssignShl kAssignSar ' +
    'kAssignShr kAssignMul kAssignDiv kAssignMod kAssignExp kAssignAdd kAssignSub';
begin
  Check(IsAutoSemicolon, 'kSemicolon kRightBrace kEos');
  Check(IsAnyIdentifier, kNames);
  Check(IsCallable, 'kSuper ' + kNames);
  Check(IsStrictReservedWord, 'kYield kLet kStatic kFutureStrictReservedWord kEscapedStrictReservedWord');
  Check(IsLiteral, 'kNullLiteral kTrueLiteral kFalseLiteral kNumber kSmi kBigInt kString');
  Check(IsAssignmentOp, 'kInit kAssign ' + kAssign);
  Check(IsArrowOrAssignmentOp, 'kArrow kInit kAssign ' + kAssign);
  Check(IsBinaryOp, 'kComma kNullish kOr kAnd kBitOr kBitXor kBitAnd kShl kSar kShr kMul kDiv kMod kExp kAdd kSub');
  Check(IsCompareOp,
    'kEq kEqStrict kNotEq kNotEqStrict kLessThan kGreaterThan kLessThanEq kGreaterThanEq kInstanceOf kIn');
  Check(IsEqualityOp, 'kEq kEqStrict');
  Check(IsUnaryOp, 'kAdd kSub kNot kBitNot kDelete kTypeOf kVoid');
  Check(IsPropertyOrCall, 'kTemplateSpan kTemplateTail kPeriod kLeftBracket kQuestionPeriod kLeftParen');
  Check(IsMember, 'kTemplateSpan kTemplateTail kPeriod kLeftBracket');
  Check(IsTemplate, 'kTemplateSpan kTemplateTail');
  Check(IsProperty, 'kPeriod kLeftBracket');
  Check(IsCountOp, 'kInc kDec');
  Check(IsUnaryOrCountOp, 'kAdd kSub kNot kBitNot kDelete kTypeOf kVoid kInc kDec');
  Check(IsShiftOp, 'kShl kSar kShr');
end;

{ each word of the language, and the same with a letter less or more }
procedure ScanKeywords;
var
  Token: TToken;
  Word: UnicodeString;

  { is the text one single token? }
  function IsWord(const Text: UnicodeString; Expected: TToken): Boolean;
  var
    Tokens: TTokens;
  begin
    Tokens := TokensOf(Text);
    Result := (Length(Tokens) = 2) and (Tokens[0] = Expected) and (Tokens[1] = TToken.kEos);
  end;

begin
  for Token := Low(TToken) to High(TToken) do
  begin
    Word := UnicodeString(kTokenStrings[Token]);
    { only words, not signs }
    if (Word = '') or (Word[1] < 'a') or (Word[1] > 'z') then
      Continue;
    EXPECT_TRUE(IsWord(Word, Token), string(Word));
    EXPECT_TRUE(IsWord(Copy(Word, 1, Length(Word) - 1), TToken.kIdentifier), string(Word) + ', shorter');
    EXPECT_TRUE(IsWord(Word + 'z', TToken.kIdentifier), string(Word) + 'z');
    EXPECT_TRUE(IsWord(Word + '0', TToken.kIdentifier), string(Word) + '0');
    EXPECT_TRUE(IsWord(Word + '_', TToken.kIdentifier), string(Word) + '_');
    EXPECT_TRUE(IsWord(Copy(Word, 1, Length(Word) - 1) + '_', TToken.kIdentifier), string(Word) + ', with _ at the end');
  end;
end;

{ the parser can leave out a part that it knows already }
procedure StreamScanner;

  procedure Check(const Text: UnicodeString; const Expected: string; SkipFrom, SkipTo: LongInt);
  var
    Scanner: TScanner;
    Tokens: TTokens;
  begin
    Tokens := nil;
    Scanner := TScanner.Create(Text);
    Scanner.Initialize;
    repeat
      Tokens := Concat(Tokens, [Scanner.Next]);
      { as soon as this place is reached }
      if Scanner.Current.Location.Stop = SkipFrom then
        Scanner.SeekForward(SkipTo);
    until Scanner.Current.Token = TToken.kEos;
    EXPECT_EQ(Expected, Trim(Names(Tokens)));
    Scanner.Free;
  end;

begin
  Check('{ foo get for : */ <- '#10#10' /*foo*/ bib',
    'kLeftBrace kIdentifier kGet kFor kColon kMul kDiv kLessThan kSub kIdentifier kEos', 0, 0);
  Check('case default const {THIS'#10'PART'#10'SKIPPED} do',
    'kCase kDefault kConst kLeftBrace kRightBrace kDo kEos', 20, 37);
  { leaves out nothing }
  Check('{}}}}', 'kLeftBrace kRightBrace kRightBrace kRightBrace kRightBrace kEos', 1, 1);
  { leaves out two brackets }
  Check('{}}}}', 'kLeftBrace kRightBrace kRightBrace kEos', 1, 3);
  { leaves out all the rest }
  Check('{}}}}', 'kLeftBrace kEos', 1, 5);
end;

{ what stands between the two lines of a regular expression }
procedure RegExpScanning;

  procedure Check(const Text, Expected: UnicodeString; ExpectedFlags: TRegExpFlags = []);
  var
    Scanner: TScanner;
    Flags: TRegExpFlags;
  begin
    Scanner := TScanner.Create(Text);
    Scanner.Initialize;
    { a / could also mean that something is divided }
    EXPECT_TRUE(Scanner.Following.Token in [TToken.kDiv, TToken.kAssignDiv], 'it begins with /');
    EXPECT_TRUE(Scanner.ScanRegExpPattern, string(Text));
    EXPECT_EQ(Expected, Scanner.Following.Literal.Text);
    if ExpectedFlags <> [] then
    begin
      EXPECT_TRUE(Scanner.ScanRegExpFlags(Flags), 'its letters');
      EXPECT_TRUE(Flags = ExpectedFlags, 'the right letters');
    end;
    Scanner.Free;
  end;

begin
  { the expression may be wrong, as that is found out only later }
  Check('/b/flipperwald', 'b');
  Check('/\x/flipperwald', '\x');
  Check('/\u/flipperwald', '\u');
  Check('/\u1/flipperwald', '\u1');
  Check('/\u12/flipperwald', '\u12');
  Check('/\u123/flipperwald', '\u123');
  Check('/\c/flipperwald', '\c');
  Check('/\c//flipperwald', '\c');
  { within square brackets a / does not end it }
  Check('/[/]/flipperwald', '[/]');
  Check('/[\s-/]/flipperwald', '[\s-/]');
  Check('/[\c/]/flipperwald', '[\c/]');
  Check('/[\c]/flipperwald', '[\c]');
  Check('/[\x]/flipperwald', '[\x]');
  Check('/[\x1]/flipperwald', '[\x1]');
  Check('/[\u]/flipperwald', '[\u]');
  Check('/[\u1]/flipperwald', '[\u1]');
  Check('/[\u12]/flipperwald', '[\u12]');
  Check('/[\u123]/flipperwald', '[\u123]');
  Check('/[\]/]/flipperwald', '[\]/]');
  Check('/\//flipperwald', '\/');
  { / and = together are a sign of their own, but not here }
  Check('/=/', '=');
  Check('/=?/', '=?');
  { all the letters that can follow }
  Check('/a/gimsuy;', 'a', [TRegExpFlag.kGlobal, TRegExpFlag.kIgnoreCase, TRegExpFlag.kMultiline, TRegExpFlag.kDotAll,
    TRegExpFlag.kUnicode, TRegExpFlag.kSticky]);
end;

{ all ways to write a number }
procedure Numbers;

  procedure Check(const Text: UnicodeString; Expected: Double);
  var
    Scanner: TScanner;
  begin
    Scanner := TScanner.Create(Text);
    Scanner.Initialize;
    { small whole numbers are of a kind of their own }
    if Scanner.Next = TToken.kSmi then
      EXPECT_DOUBLE_EQ(Expected, Scanner.Current.SmiValue)
    else
    begin
      EXPECT_TRUE(Scanner.Current.Token = TToken.kNumber, string(Text));
      if Scanner.Current.Token = TToken.kNumber then
        EXPECT_DOUBLE_EQ(Expected, Scanner.DoubleValue);
    end;
    EXPECT_TRUE(Scanner.Next = TToken.kEos, string(Text) + ' ends');
    Scanner.Free;
  end;

begin
  Check('0', 0);
  Check('1.', 1);
  Check('1.34', 1.34);
  Check('134', 134);
  { lines between the digits, to read them more easily }
  Check('1_000_000', 1000000);
  { the largest small number, and one more }
  Check('1073741823', 1073741823);
  Check('1073741824', 1073741824);
  Check('99999999999', 99999999999.0);
  Check('134e44', 134e44);
  Check('134.e44', 134e44);
  Check('134.44e44', 134.44e44);
  Check('.44', 0.44);
  { the smallest number that there is }
  Check('5e-324', 5e-324);
  { too large, so it is endless }
  Check('1e400', 1 / Double(0));
  Check('1e-400', 0);
  { to the bases 16, 2 and 8 }
  Check('0x1fF', 511);
  Check('0b1_01', 5);
  Check('0o17', 15);
  { 8 is no digit to the base 8, so this one is to the base 10 }
  Check('017', 15);
  Check('018', 18);
  Check('08.5', 8.5);
  { to the even one of two that are as near }
  Check('0x20000000000001', 9007199254740992.0);
  Check('0x20000000000003', 9007199254740996.0);
  Check('0x2000000000000101', 2305843009213694208.0);
  Check('0x1000000000000000000000000000000000000000', 91343852333181432387730302044767688728495783936.0);
  { whole numbers of any size }
  Expect('123n', 'kBigInt kEos');
  Expect('0x1n', 'kBigInt kEos');
  { what is wrong }
  Expect('012n', 'kIllegal');
  Expect('1.5n', 'kIllegal');
  Expect('1__0', 'kIllegal');
  Expect('1_', 'kIllegal');
  Expect('0_1', 'kIllegal');
  Expect('3in', 'kIllegal');
  Expect('0b2', 'kIllegal');
  Expect('1e', 'kIllegal');
end;

{ the text of the first token, and ! behind it if there are escape sequences in it }
function LiteralOf(const Text: UnicodeString): UnicodeString;
var
  Scanner: TScanner;
begin
  Scanner := TScanner.Create(Text);
  Scanner.Initialize;
  if Scanner.Next = TToken.kIllegal then
  begin
    Str(Scanner.Error, Result);
    Scanner.Free;
    Exit;
  end;
  Result := Scanner.Current.Literal.Text;
  if Scanner.Current.ContainsEscapes then
    Result := Result + '!';
  Scanner.Free;
end;

{ in texts and in names }
procedure EscapeSequences;
begin
  EXPECT_EQ(UnicodeString('it''s'), LiteralOf('"it''s"'));
  EXPECT_EQ(UnicodeString(#8#12#10#13#9#11'\"!'), LiteralOf('"\b\f\n\r\t\v\\\""'));
  { a line that goes on in the next one }
  EXPECT_EQ(UnicodeString('ab!'), LiteralOf('"a\'#13#10'b"'));
  EXPECT_EQ(UnicodeString('Aa!'), LiteralOf('"\x41\u0061"'));
  EXPECT_EQ(UnicodeString(#$D83D#$DE00'!'), LiteralOf('"\u{1f600}"'));
  EXPECT_EQ(UnicodeString(#0'!'), LiteralOf('"\0"'));
  { the largest number to the base 8 is 377, so this one ends after two digits }
  EXPECT_EQ(UnicodeString('?8!'), LiteralOf('"\778"'));
  { too few digits, or too large }
  EXPECT_EQ(UnicodeString('kInvalidHexEscapeSequence'), LiteralOf('"\x4"'));
  EXPECT_EQ(UnicodeString('kInvalidUnicodeEscapeSequence'), LiteralOf('"\u004"'));
  EXPECT_EQ(UnicodeString('kUndefinedUnicodeCodePoint'), LiteralOf('"\u{110000}"'));
  { a text must end in its line }
  EXPECT_EQ(UnicodeString('kNone'), LiteralOf('"a'#10'"'));
  { a name may be written that way too }
  EXPECT_EQ(UnicodeString('ab!'), LiteralOf('\u0061b'));
  EXPECT_EQ(UnicodeString(#$E9't'#$E9), LiteralOf(#$E9't'#$E9));
  { but a word of the language is then none any more }
  Expect('v\u0061r', 'kEscapedKeyword kEos');
  Expect('l\u0065t', 'kEscapedStrictReservedWord kEos');
  Expect('\u0061wait', 'kAwait kEos');
  { a name that only the class itself can see }
  Expect('#priv', 'kPrivateName kEos');
  Expect('# priv', 'kIllegal');
  Expect('\u0031a', 'kIllegal');
  Expect(#$D835#$DC00'x = 1', 'kIdentifier kAssign kSmi kEos');
end;

{ texts with parts that are calculated }
procedure Templates;
var
  Scanner: TScanner;
begin
  Scanner := TScanner.Create('`a\n${b}\u{'#13#10'c`');
  Scanner.Initialize;
  EXPECT_TRUE(Scanner.Next = TToken.kTemplateSpan, 'the beginning');
  { what it means, and how it was written }
  EXPECT_EQ(UnicodeString('a'#10), Scanner.Current.Literal.Text);
  EXPECT_EQ(UnicodeString('a\n'), Scanner.Current.RawLiteral.Text);
  EXPECT_TRUE(Scanner.Next = TToken.kIdentifier, 'what is within');
  EXPECT_TRUE(Scanner.Following.Token = TToken.kRightBrace, 'its end');
  { only the parser knows that this bracket ends the part within }
  EXPECT_TRUE(Scanner.ScanTemplateContinuation = TToken.kTemplateTail, 'the rest');
  EXPECT_TRUE(Scanner.Next = TToken.kTemplateTail, 'the rest');
  { the end of a line is always the same }
  EXPECT_EQ(UnicodeString('\u{'#10'c'), Scanner.Current.RawLiteral.Text);
  EXPECT_TRUE(Scanner.Current.InvalidTemplateEscapeMessage = TMessageTemplate.kInvalidUnicodeEscapeSequence,
    'a wrong escape sequence');
  EXPECT_TRUE(Scanner.Error = TMessageTemplate.kNone, 'which may be no error');
  Scanner.Free;
end;

{ of one line, of several, and those of old web pages }
procedure Comments;
var
  Scanner: TScanner;
begin
  Expect('a/*b*//**//***/c//d', 'kIdentifier kIdentifier kEos');
  Expect('/* b', 'kIllegal');
  { the first line may say which program is to run the file }
  Expect('#!/bin/x'#10'a', 'kIdentifier kEos');
  Expect('a --> b', 'kIdentifier kDec kGreaterThan kIdentifier kEos');
  { this counts as a comment only at the beginning of a line }
  Expect('a'#10'--> b', 'kIdentifier kEos');
  { a comment over two lines is also the end of a line }
  Expect('/*'#10'*/ --> b', 'kEos');
  { modules do not have these }
  Expect('<!-- a', 'kIllegal', True);
  Expect('a <!-- b --> c', 'kIdentifier kEos');
  Expect('a <!-- b --> c', 'kIdentifier kIllegal', True);
  { ?. before a digit is not one sign }
  Expect('a ?.b ?.5:c ?? d ??= e', 'kIdentifier kQuestionPeriod kIdentifier kConditional kNumber kColon kIdentifier ' +
    'kNullish kIdentifier kAssignNullish kIdentifier kEos');
  { comments that say where the script comes from; one with a space in it does not count }
  Scanner := TScanner.Create('//# sourceURL=a.js '#10'//@ sourceMappingURL= b.map'#10'//# sourceURL=a b');
  Scanner.Initialize;
  EXPECT_TRUE(Scanner.Next = TToken.kEos, 'only comments');
  EXPECT_EQ(UnicodeString(''), Scanner.SourceUrl.Text);
  EXPECT_EQ(UnicodeString('b.map'), Scanner.SourceMappingUrl.Text);
  Scanner.Free;
end;

{ each text is kept only once, so that comparing two means comparing two pointers }
procedure AstStrings;
var
  Factory: TAstValueFactory;
  Index: LongWord;
  I: LongInt;
begin
  ActiveZone := TZone.Create;
  Factory := TAstValueFactory.Create;
  EXPECT_TRUE(Factory.GetString('length') = Factory[TAstString.kLengthString], 'each is there once');
  EXPECT_TRUE(Factory.GetString('x') = Factory.OneCharacterString(Ord('x')), 'also one of one character');
  { so many that the table must grow }
  for I := 0 to 9999 do
    Factory.GetString(UnicodeString(IntToStr(I)));
  EXPECT_TRUE(Factory.GetString('77') = Factory.GetString('77'), 'among many');
  EXPECT_TRUE(Factory.GetString('77').AsArrayIndex(Index) and (Index = 77), 'a number');
  { the last number that can be a place in an array }
  EXPECT_TRUE(Factory.GetString('4294967294').AsArrayIndex(Index), 'the largest one');
  EXPECT_FALSE(Factory.GetString('4294967295').AsArrayIndex(Index), 'one more');
  EXPECT_TRUE(Factory.GetString('4294967295').IsIntegerIndex, 'it is a number still');
  EXPECT_FALSE(Factory.GetString('07').AsArrayIndex(Index), 'written otherwise');
  EXPECT_TRUE(Factory.GetString(#$E9).IsOneByte, '8 bits');
  EXPECT_FALSE(Factory.GetString(#$151).IsOneByte, '16 bits');
  EXPECT_TRUE(Factory.GetString('ab').Compare(Factory.GetString('b')) < 0, 'in order');
  { a text made of parts }
  EXPECT_EQ(UnicodeString('get x'), Factory.NewConsString(Factory[TAstString.kGetSpaceString],
    Factory.GetString('x')).Text);
  Factory.Free;
  FreeAndNil(ActiveZone);
end;

procedure RegisterTests;
begin
  TEST('ScannerTest', 'Bookmarks', Bookmarks);
  TEST('ScannerTest', 'AllThePushbacks', AllThePushbacks);
  TEST('ScannerTest', 'PeekAheadAhead', PeekAheadAhead);
  TEST('ScannerTest', 'Numbers', Numbers);
  TEST('ScannerTest', 'EscapeSequences', EscapeSequences);
  TEST('ScannerTest', 'Templates', Templates);
  TEST('ScannerTest', 'Comments', Comments);
  TEST('ParsingTest', 'KindsOfTokens', KindsOfTokens);
  TEST('ParsingTest', 'ScanKeywords', ScanKeywords);
  TEST('ParsingTest', 'StreamScanner', StreamScanner);
  TEST('ParsingTest', 'RegExpScanning', RegExpScanning);
  TEST('AstValueTest', 'Strings', AstStrings);
end;

end.
