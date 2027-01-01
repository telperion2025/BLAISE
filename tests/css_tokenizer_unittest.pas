{ css_tokenizer_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/parser/css_tokenizer_test.cc. Copyright 2014-2016 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit css_tokenizer_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, blink.string_view, blink.string_functions, blink.css_tokenizer;

{ the same kind, and the same content if the kind has any }
procedure CompareTokens(const Expected, Actual: TCSSParserToken);
begin
  EXPECT_EQ(Ord(Expected.GetType), Ord(Actual.GetType));
  if Expected.GetType <> Actual.GetType then Exit;
  case Expected.GetType of
    kDelimiterToken:
      EXPECT_EQ(Ord(Expected.Delimiter), Ord(Actual.Delimiter));
    kIdentToken, kFunctionToken, kStringToken, kUrlToken:
      EXPECT_EQ(Expected.Value.ToString, Actual.Value.ToString);
    kDimensionToken, kNumberToken, kPercentageToken:
      begin
        EXPECT_EQ(Expected.Value.ToString, Actual.Value.ToString);
        { the sign matters only for a plain number }
        if Expected.GetType = kNumberToken then
          EXPECT_EQ(Ord(Expected.GetNumericSign), Ord(Actual.GetNumericSign));
        EXPECT_EQ(Ord(Expected.GetNumericValueType), Ord(Actual.GetNumericValueType));
        EXPECT_DOUBLE_EQ(Expected.NumericValue, Actual.NumericValue);
      end;
    kUnicodeRangeToken:
      begin
        EXPECT_EQ(Expected.UnicodeRangeStart, Actual.UnicodeRangeStart);
        EXPECT_EQ(Expected.UnicodeRangeEnd, Actual.UnicodeRangeEnd);
      end;
    kHashToken:
      begin
        EXPECT_EQ(Expected.Value.ToString, Actual.Value.ToString);
        EXPECT_EQ(Ord(Expected.GetHashTokenType), Ord(Actual.GetHashTokenType));
      end;
  end;
end;

{ the end of the text comes after them }
procedure TestTokens(const Text: UnicodeString; const Tokens: array of TCSSParserToken;
  UnicodeRangesAllowed: Boolean = False);
var
  Stream: TCSSParserTokenStream;
  Enable: TCSSParserTokenStream.TEnableUnicodeRanges;
  I: LongInt;
begin
  { a range like U+26 is a token only in the description of a font }
  Stream.Init(Text);
  Enable.Enter(Stream, UnicodeRangesAllowed);
  for I := 0 to High(Tokens) do
  begin
    CompareTokens(Tokens[I], Stream.Peek^);
    if Stream.AtEnd then Break;
    Stream.ConsumeRaw;
  end;
  if (Length(Tokens) < 3) and not Stream.AtEnd then EXPECT_TRUE(False, 'there is more');
  Enable.Leave;
end;

{ a token holds no text, but only points to it }
var
  { the texts of the tokens that are waited for }
  Kept: array[0..15] of UnicodeString;
  KeptCount: LongInt;

function Keep(const S: UnicodeString): TStringView;
begin
  { sixteen are enough for one test, then the first is used again }
  KeptCount := (KeptCount + 1) and 15;
  Kept[KeptCount] := S;
  Result := TStringView.Create(Kept[KeptCount]);
end;

{ one character, which may need two code units }
function FromUChar32(C: LongInt): UnicodeString;
begin
  Result := '';
  AppendCodePoint(Result, C);
end;

{ short names for all kinds of tokens, so that the tests are easy to read }
function Ident(const S: UnicodeString): TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kIdentToken, Keep(S));
end;

function AtKeyword(const S: UnicodeString): TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kAtKeywordToken, Keep(S));
end;

function GetString(const S: UnicodeString): TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kStringToken, Keep(S));
end;

function Func(const S: UnicodeString): TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kFunctionToken, Keep(S));
end;

function Url(const S: UnicodeString): TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kUrlToken, Keep(S));
end;

function GetHash(const S: UnicodeString; HashType: THashTokenType): TCSSParserToken;
begin
  Result := TCSSParserToken.CreateHash(HashType, Keep(S));
end;

function Delim(C: WideChar): TCSSParserToken;
begin
  Result := TCSSParserToken.CreateDelimiter(C);
end;

function UnicodeRng(First, Last: LongInt): TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kUnicodeRangeToken);
  Result.UnicodeRangeStart := First;
  Result.UnicodeRangeEnd := Last;
end;

function Number(ValueType: TNumericValueType; Value: Double; Sign: TNumericSign): TCSSParserToken;
begin
  Result := TCSSParserToken.CreateNumber(Value, ValueType, Sign);
end;

function Dimension(ValueType: TNumericValueType; Value: Double; const S: UnicodeString): TCSSParserToken;
begin
  Result := Number(ValueType, Value, kNoSign);
  Result.ConvertToDimensionWithUnit(Keep(S));
end;

function Percentage(ValueType: TNumericValueType; Value: Double): TCSSParserToken;
begin
  Result := Number(ValueType, Value, kNoSign);
  Result.ConvertToPercentage;
end;

function Whitespace: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kWhitespaceToken);
end;

function Colon: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kColonToken);
end;

function Semicolon: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kSemicolonToken);
end;

function Comma: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kCommaToken);
end;

function IncludeMatch: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kIncludeMatchToken);
end;

function DashMatch: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kDashMatchToken);
end;

function PrefixMatch: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kPrefixMatchToken);
end;

function SuffixMatch: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kSuffixMatchToken);
end;

function SubstringMatch: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kSubstringMatchToken);
end;

function Column: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kColumnToken);
end;

function Cdo: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kCDOToken);
end;

function Cdc: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kCDCToken);
end;

function LeftParenthesis: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kLeftParenthesisToken);
end;

function RightParenthesis: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kRightParenthesisToken);
end;

function LeftBracket: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kLeftBracketToken);
end;

function RightBracket: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kRightBracketToken);
end;

function LeftBrace: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kLeftBraceToken);
end;

function RightBrace: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kRightBraceToken);
end;

function BadString: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kBadStringToken);
end;

function BadUrl: TCSSParserToken;
begin
  Result := TCSSParserToken.Create(kBadUrlToken);
end;

{ a sign that is a token by itself }
procedure CSSTokenizerTest_SingleCharacterTokens;
begin
  TestTokens('(', [LeftParenthesis]);
  TestTokens(')', [RightParenthesis]);
  TestTokens('[', [LeftBracket]);
  TestTokens(']', [RightBracket]);
  TestTokens(',', [Comma]);
  TestTokens(':', [Colon]);
  TestTokens(';', [Semicolon]);
  TestTokens(')[', [RightParenthesis, LeftBracket]);
  TestTokens('[)', [LeftBracket, RightParenthesis]);
  TestTokens('{}', [LeftBrace, RightBrace]);
  TestTokens(',,', [Comma, Comma]);
end;

{ several signs that belong together, and the longest one wins }
procedure CSSTokenizerTest_MultipleCharacterTokens;
begin
  TestTokens('~=', [IncludeMatch]);
  TestTokens('|=', [DashMatch]);
  TestTokens('^=', [PrefixMatch]);
  TestTokens('$=', [SuffixMatch]);
  TestTokens('*=', [SubstringMatch]);
  TestTokens('||', [Column]);
  TestTokens('|||', [Column, Delim('|')]);
  TestTokens('<!--', [Cdo]);
  TestTokens('<!---', [Cdo, Delim('-')]);
  TestTokens('-->', [Cdc]);
end;

{ signs without a meaning of their own }
procedure CSSTokenizerTest_DelimiterToken;
begin
  TestTokens('^', [Delim('^')]);
  TestTokens('*', [Delim('*')]);
  TestTokens('%', [Delim('%')]);
  TestTokens('~', [Delim('~')]);
  TestTokens('|', [Delim('|')]);
  TestTokens('&', [Delim('&')]);
  TestTokens(#127, [Delim(#127)]);
  TestTokens(#1, [Delim(#1)]);
  TestTokens('~-', [Delim('~'), Delim('-')]);
  TestTokens('^|', [Delim('^'), Delim('|')]);
  TestTokens('$~', [Delim('$'), Delim('~')]);
  TestTokens('*^', [Delim('*'), Delim('^')]);
end;

{ spaces and all kinds of line ends together are one token }
procedure CSSTokenizerTest_WhitespaceTokens;
begin
  TestTokens('   ', [Whitespace]);
  TestTokens(#10#13'S', [Whitespace, Ident('S')]);
  TestTokens('   *', [Whitespace, Delim('*')]);
  TestTokens(#13#10#12#9'2', [Whitespace, Number(kIntegerValueType, 2, kNoSign)]);
end;

{ a character by its number, with one space behind it that belongs to it }
procedure CSSTokenizerTest_Escapes;
var Replacement: UnicodeString;
begin
  { at most six digits, and other letters end it earlier }
  TestTokens('hel\6Co', [Ident('hello')]);
  TestTokens('\26 B', [Ident('&B')]);
  TestTokens('''hel\6c o''', [GetString('hello')]);
  TestTokens('''spac\65'#13#10's''', [GetString('spaces')]);
  TestTokens('spac\65'#13#10's', [Ident('spaces')]);
  { this is two line ends, of which only the first belongs to the number }
  TestTokens('spac\65'#10#13's', [Ident('space'), Whitespace, Ident('s')]);
  TestTokens('sp\61'#9'c\65'#12's', [Ident('spaces')]);
  TestTokens('hel\6c  o', [Ident('hell'), Whitespace, Ident('o')]);
  { a line end cannot be written this way }
  TestTokens('test\'#10, [Ident('test'), Delim('\'), Whitespace]);
  TestTokens('test\D799', [Ident('test' + FromUChar32($D799))]);
  TestTokens('\E000', [Ident(FromUChar32($E000))]);
  { any other character stands for itself }
  TestTokens('te\s\t', [Ident('test')]);
  TestTokens('spaces\ in\'#9'ident', [Ident('spaces in'#9'ident')]);
  TestTokens('\.\,\:\!', [Ident('.,:!')]);
  TestTokens('\'#13, [Delim('\'), Whitespace]);
  TestTokens('\'#12, [Delim('\'), Whitespace]);
  TestTokens('\'#13#10, [Delim('\'), Whitespace]);
  { 0, half characters and numbers that are too large become the sign for a
    wrong character }
  Replacement := FromUChar32($FFFD);
  TestTokens('null\'#0, [Ident('null' + Replacement)]);
  TestTokens('null\'#0#0, [Ident('null' + Replacement + Replacement)]);
  TestTokens('null\0', [Ident('null' + Replacement)]);
  TestTokens('null\0000', [Ident('null' + Replacement)]);
  TestTokens('large\110000', [Ident('large' + Replacement)]);
  TestTokens('large\23456a', [Ident('large' + Replacement)]);
  TestTokens('surrogate\D800', [Ident('surrogate' + Replacement)]);
  TestTokens('surrogate\0DABC', [Ident('surrogate' + Replacement)]);
  TestTokens('\00DFFFsurrogate', [Ident(Replacement + 'surrogate')]);
  TestTokens('\10fFfF', [Ident(FromUChar32($10FFFF))]);
  TestTokens('\10fFfF0', [Ident(FromUChar32($10FFFF) + '0')]);
  TestTokens('\10000000', [Ident(FromUChar32($100000) + '00')]);
  TestTokens('eof\', [Ident('eof' + Replacement)]);
end;

{ names: everything from $80 on counts as a letter }
procedure CSSTokenizerTest_IdentToken;
begin
  TestTokens('simple-ident', [Ident('simple-ident')]);
  TestTokens('testing123', [Ident('testing123')]);
  TestTokens('hello!', [Ident('hello'), Delim('!')]);
  TestTokens('world'#5, [Ident('world'), Delim(#5)]);
  TestTokens('_under score', [Ident('_under'), Whitespace, Ident('score')]);
  TestTokens('-_underscore', [Ident('-_underscore')]);
  TestTokens('-text', [Ident('-text')]);
  TestTokens('-\6d', [Ident('-m')]);
  TestTokens('--abc', [Ident('--abc')]);
  TestTokens('--', [Ident('--')]);
  TestTokens('--11', [Ident('--11')]);
  TestTokens('---', [Ident('---')]);
  TestTokens(FromUChar32($2003), [Ident(FromUChar32($2003))]);
  TestTokens(FromUChar32($A0), [Ident(FromUChar32($A0))]);
  TestTokens(FromUChar32($1234), [Ident(FromUChar32($1234))]);
  TestTokens(FromUChar32($12345), [Ident(FromUChar32($12345))]);
  { the same sign for 0 and for halves }
  TestTokens(#0, [Ident(FromUChar32($FFFD))]);
  TestTokens('ab'#0'c', [Ident('ab' + FromUChar32($FFFD) + 'c')]);
  TestTokens('ab'#0'c', [Ident('ab' + FromUChar32($FFFD) + 'c')]);
  TestTokens(FromUChar32($D800), [Ident(FromUChar32($FFFD))]);
  TestTokens('foo' + FromUChar32($D800), [Ident('foo' + FromUChar32($FFFD))]);
  TestTokens(FromUChar32($D800) + 'foo', [Ident(FromUChar32($FFFD) + 'foo')]);
  TestTokens('f' + FromUChar32($D800) + 'oo', [Ident('f' + FromUChar32($FFFD) + 'oo')]);
  TestTokens(FromUChar32($DBFF), [Ident(FromUChar32($FFFD))]);
  TestTokens(FromUChar32($DC00), [Ident(FromUChar32($FFFD))]);
  TestTokens(FromUChar32($DFFF), [Ident(FromUChar32($FFFD))]);
  TestTokens(FromUChar32($10000), [Ident(FromUChar32($10000))]);
  TestTokens(FromUChar32($1F600), [Ident(FromUChar32($1F600))]);
  TestTokens('foo' + FromUChar32($1F600), [Ident('foo' + FromUChar32($1F600))]);
  TestTokens(FromUChar32($1F600) + 'foo', [Ident(FromUChar32($1F600) + 'foo')]);
  TestTokens(FromUChar32($10FFFF), [Ident(FromUChar32($10FFFF))]);
  { long enough that several characters are looked at together }
  TestTokens('abcdefghijklmnopqr' + FromUChar32($D800), [Ident('abcdefghijklmnopqr' + FromUChar32($FFFD))]);
  TestTokens('abcdefghijklmnopqr' + FromUChar32($DC00), [Ident('abcdefghijklmnopqr' + FromUChar32($FFFD))]);
 
    TestTokens('abcdefghijklmnopqr' + FromUChar32($D800) + 'suffix',
      [Ident('abcdefghijklmnopqr' + FromUChar32($FFFD) + 'suffix')]);
  TestTokens('abcdefghijklmnopqr' + FromUChar32($1F600), [Ident('abcdefghijklmnopqr' + FromUChar32($1F600))]);
 
    TestTokens('abcdefghijklmnopqr' + FromUChar32($1F600) + 'suffix',
      [Ident('abcdefghijklmnopqr' + FromUChar32($1F600) + 'suffix')]);
end;

{ a name with a bracket directly behind it }
procedure CSSTokenizerTest_FunctionToken;
begin
  TestTokens('scale(2)', [Func('scale'), Number(kIntegerValueType, 2, kNoSign), RightParenthesis]);
  TestTokens('foo-bar\ baz(', [Func('foo-bar baz')]);
  TestTokens('fun\(ction(', [Func('fun(ction')]);
  TestTokens('-foo(', [Func('-foo')]);
  { with quotation marks url is a usual function }
  TestTokens('url("foo.gif"', [Func('url'), GetString('foo.gif')]);
  TestTokens('foo(  ''bar.gif''', [Func('foo'), Whitespace, GetString('bar.gif')]);
  TestTokens('url(  ''bar.gif''', [Func('url'), GetString('bar.gif')]);
end;

{ a name behind an @ }
procedure CSSTokenizerTest_AtKeywordToken;
begin
  TestTokens('@at-keyword', [AtKeyword('at-keyword')]);
  TestTokens('@testing123', [AtKeyword('testing123')]);
  TestTokens('@hello!', [AtKeyword('hello'), Delim('!')]);
  TestTokens('@-text', [AtKeyword('-text')]);
  TestTokens('@--abc', [AtKeyword('--abc')]);
  TestTokens('@--', [AtKeyword('--')]);
  TestTokens('@--11', [AtKeyword('--11')]);
  TestTokens('@---', [AtKeyword('---')]);
  TestTokens('@\ ', [AtKeyword(' ')]);
  TestTokens('@-\ ', [AtKeyword('- ')]);
  { no name, so the @ stands alone }
  TestTokens('@@', [Delim('@'), Delim('@')]);
  TestTokens('@2', [Delim('@'), Number(kIntegerValueType, 2, kNoSign)]);
  TestTokens('@-1', [Delim('@'), Number(kIntegerValueType, -1, kMinusSign)]);
end;

{ an address without quotation marks is one token }
procedure CSSTokenizerTest_UrlToken;
begin
  TestTokens('url(foo.gif)', [Url('foo.gif')]);
  TestTokens('urL(https://example.com/cats.png)', [Url('https://example.com/cats.png')]);
  TestTokens('uRl(what-a.crazy^URL~this\ is!)', [Url('what-a.crazy^URL~this is!')]);
  TestTokens('uRL(123#test)', [Url('123#test')]);
  TestTokens('Url(escapes\ \"\''\)\()', [Url('escapes "'')(')]);
  TestTokens('UrL(   whitespace   )', [Url('whitespace')]);
  { the end of the text ends it too }
  TestTokens('URl( whitespace-eof ', [Url('whitespace-eof')]);
  TestTokens('URL(eof', [Url('eof')]);
  TestTokens('url(not/*a*/comment)', [Url('not/*a*/comment')]);
  TestTokens('urL()', [Url('')]);
  { what may not be in an address spoils it up to the bracket }
  TestTokens('uRl(white space),', [BadUrl, Comma]);
  TestTokens('Url(b(ad),', [BadUrl, Comma]);
  TestTokens('uRl(ba''d):', [BadUrl, Colon]);
  TestTokens('urL(b"ad):', [BadUrl, Colon]);
  TestTokens('uRl(b"ad):', [BadUrl, Colon]);
  TestTokens('Url(b\'#13'ad):', [BadUrl, Colon]);
  TestTokens('url(b\'#10'ad):', [BadUrl, Colon]);
  TestTokens('url(/*''bad'')*/', [BadUrl, Delim('*'), Delim('/')]);
  TestTokens('url(ba''d\\))', [BadUrl, RightParenthesis]);
end;

{ a text in one kind of quotation marks or the other }
procedure CSSTokenizerTest_StringToken;
begin
  TestTokens('''text''', [GetString('text')]);
  TestTokens('"text"', [GetString('text')]);
  TestTokens('''testing, 123!''', [GetString('testing, 123!')]);
  TestTokens('''es\''ca\"pe''', [GetString('es''ca"pe')]);
  TestTokens('''"quotes"''', [GetString('"quotes"')]);
  TestTokens('"''quotes''"', [GetString('''quotes''')]);
  { the other kind does not end it }
  TestTokens('"mismatch''', [GetString('mismatch''')]);
  TestTokens('''text'#5#9#11'''', [GetString('text'#5#9#11)]);
  TestTokens('"end on eof', [GetString('end on eof')]);
  { a line end behind a backslash is left out }
  TestTokens('''esca\'#10'ped''', [GetString('escaped')]);
  TestTokens('"esc\'#12'aped"', [GetString('escaped')]);
  TestTokens('''new\'#13'line''', [GetString('newline')]);
  TestTokens('"new\'#13#10'line"', [GetString('newline')]);
  { a line end without one spoils the text }
  TestTokens('''bad'#10'string', [BadString, Whitespace, Ident('string')]);
  TestTokens('''bad'#13'string', [BadString, Whitespace, Ident('string')]);
  TestTokens('''bad'#13#10'string', [BadString, Whitespace, Ident('string')]);
  TestTokens('''bad'#12'string', [BadString, Whitespace, Ident('string')]);
  TestTokens(''''#0'''', [GetString(FromUChar32($FFFD))]);
  TestTokens('''hel'#0'lo''', [GetString('hel' + FromUChar32($FFFD) + 'lo')]);
  TestTokens('''h\65l'#0'lo''', [GetString('hel' + FromUChar32($FFFD) + 'lo')]);
end;

{ a colour or the name of an element; only the second kind is a name }
procedure CSSTokenizerTest_HashToken;
begin
  TestTokens('#id-selector', [GetHash('id-selector', kHashTokenId)]);
  TestTokens('#FF7700', [GetHash('FF7700', kHashTokenId)]);
  TestTokens('#3377FF', [GetHash('3377FF', kHashTokenUnrestricted)]);
  TestTokens('#\ ', [GetHash(' ', kHashTokenId)]);
  TestTokens('# ', [Delim('#'), Whitespace]);
  TestTokens('#\'#10, [Delim('#'), Delim('\'), Whitespace]);
  TestTokens('#\'#13#10, [Delim('#'), Delim('\'), Whitespace]);
  TestTokens('#!', [Delim('#'), Delim('!')]);
end;

{ with a point or an exponent it is no integer, whatever its value }
procedure CSSTokenizerTest_NumberToken;
begin
  TestTokens('10', [Number(kIntegerValueType, 10, kNoSign)]);
  TestTokens('12.0', [Number(kNumberValueType, 12, kNoSign)]);
  TestTokens('+45.6', [Number(kNumberValueType, 45.6, kPlusSign)]);
  TestTokens('-7', [Number(kIntegerValueType, -7, kMinusSign)]);
  TestTokens('010', [Number(kIntegerValueType, 10, kNoSign)]);
  TestTokens('10e0', [Number(kNumberValueType, 10, kNoSign)]);
  TestTokens('12e3', [Number(kNumberValueType, 12000, kNoSign)]);
  TestTokens('3e+1', [Number(kNumberValueType, 30, kNoSign)]);
  TestTokens('12E-1', [Number(kNumberValueType, 1.2, kNoSign)]);
  TestTokens('.7', [Number(kNumberValueType, 0.7, kNoSign)]);
  TestTokens('-.3', [Number(kNumberValueType, -0.3, kMinusSign)]);
  TestTokens('+637.54e-2', [Number(kNumberValueType, 6.3754, kPlusSign)]);
  TestTokens('-12.34E+2', [Number(kNumberValueType, -1234, kMinusSign)]);
  { the sign must be directly in front }
  TestTokens('+ 5', [Delim('+'), Whitespace, Number(kIntegerValueType, 5, kNoSign)]);
  TestTokens('-+12', [Delim('-'), Number(kIntegerValueType, 12, kPlusSign)]);
  TestTokens('+-21', [Delim('+'), Number(kIntegerValueType, -21, kMinusSign)]);
  TestTokens('++22', [Delim('+'), Number(kIntegerValueType, 22, kPlusSign)]);
  { a point without a digit does not belong to it }
  TestTokens('13.', [Number(kIntegerValueType, 13, kNoSign), Delim('.')]);
  TestTokens('1.e2', [Number(kIntegerValueType, 1, kNoSign), Delim('.'), Ident('e2')]);
  TestTokens('2e3.5', [Number(kNumberValueType, 2000, kNoSign), Number(kNumberValueType, 0.5, kNoSign)]);
  TestTokens('2e3.', [Number(kNumberValueType, 2000, kNoSign), Delim('.')]);
  TestTokens('1000000000000000000000000', [Number(kIntegerValueType, 1e24, kNoSign)]);
end;

{ a number with a name directly behind it }
procedure CSSTokenizerTest_DimensionToken;
begin
  TestTokens('10px', [Dimension(kIntegerValueType, 10, 'px')]);
  TestTokens('12.0em', [Dimension(kNumberValueType, 12, 'em')]);
  TestTokens('-12.0em', [Dimension(kNumberValueType, -12, 'em')]);
  TestTokens('+45.6__qem', [Dimension(kNumberValueType, 45.6, '__qem')]);
  { an e that is no exponent }
  TestTokens('5e', [Dimension(kIntegerValueType, 5, 'e')]);
  TestTokens('5px-2px', [Dimension(kIntegerValueType, 5, 'px-2px')]);
  TestTokens('5e-', [Dimension(kIntegerValueType, 5, 'e-')]);
  TestTokens('5\ ', [Dimension(kIntegerValueType, 5, ' ')]);
  TestTokens('40\70\78', [Dimension(kIntegerValueType, 40, 'px')]);
  TestTokens('4e3e2', [Dimension(kNumberValueType, 4000, 'e2')]);
  TestTokens('0x10px', [Dimension(kIntegerValueType, 0, 'x10px')]);
  TestTokens('4unit ', [Dimension(kIntegerValueType, 4, 'unit'), Whitespace]);
  TestTokens('5e+', [Dimension(kIntegerValueType, 5, 'e'), Delim('+')]);
  TestTokens('2e.5', [Dimension(kIntegerValueType, 2, 'e'), Number(kNumberValueType, 0.5, kNoSign)]);
  TestTokens('2e+.5', [Dimension(kIntegerValueType, 2, 'e'), Number(kNumberValueType, 0.5, kPlusSign)]);
end;

{ a number with a per cent sign }
procedure CSSTokenizerTest_PercentageToken;
begin
  TestTokens('10%', [Percentage(kIntegerValueType, 10)]);
  TestTokens('+12.0%', [Percentage(kNumberValueType, 12)]);
  TestTokens('-48.99%', [Percentage(kNumberValueType, -48.99)]);
  TestTokens('6e-1%', [Percentage(kNumberValueType, 0.6)]);
  TestTokens('5%%', [Percentage(kIntegerValueType, 5), Delim('%')]);
end;

{ characters from one to another, with ? for any digit }
procedure CSSTokenizerTest_UnicodeRangeToken;
begin
  TestTokens('u+012345-123456', [UnicodeRng($012345, $123456)], True);
  TestTokens('U+1234-2345', [UnicodeRng($1234, $2345)], True);
  TestTokens('u+222-111', [UnicodeRng($222, $111)], True);
  TestTokens('U+CafE-d00D', [UnicodeRng($CAFE, $D00D)], True);
  TestTokens('U+2??', [UnicodeRng($200, $2FF)], True);
  TestTokens('U+ab12??', [UnicodeRng($AB1200, $AB12FF)], True);
  TestTokens('u+??????', [UnicodeRng($000000, $FFFFFF)], True);
  TestTokens('u+??', [UnicodeRng($00, $FF)], True);
  { at most six digits, and the rest is something else }
  TestTokens('u+222+111', [UnicodeRng($222, $222), Number(kIntegerValueType, 111, kPlusSign)], True);
  TestTokens('u+12345678', [UnicodeRng($123456, $123456), Number(kIntegerValueType, 78, kNoSign)], True);
  TestTokens('u+123-12345678', [UnicodeRng($123, $123456), Number(kIntegerValueType, 78, kNoSign)], True);
  TestTokens('u+cake', [UnicodeRng($CA, $CA), Ident('ke')], True);
  TestTokens('u+1234-gggg', [UnicodeRng($1234, $1234), Ident('-gggg')], True);
  TestTokens('U+ab12???', [UnicodeRng($AB1200, $AB12FF), Delim('?')], True);
  TestTokens('u+a1?-123', [UnicodeRng($A10, $A1F), Number(kIntegerValueType, -123, kMinusSign)], True);
  TestTokens('u+1??4', [UnicodeRng($100, $1FF), Number(kIntegerValueType, 4, kNoSign)], True);
  { where they are not allowed it falls apart into other tokens }
  TestTokens('u+z', [Ident('u'), Delim('+'), Ident('z')]);
  TestTokens('u+', [Ident('u'), Delim('+')]);
  TestTokens('u+-543', [Ident('u'), Delim('+'), Number(kIntegerValueType, -543, kMinusSign)]);
  TestTokens('u+012345', [Ident('u'), Number(kIntegerValueType, 12345, kPlusSign)]);
  TestTokens('u+a', [Ident('u'), Delim('+'), Ident('a')]);
  TestTokens('u+a', [UnicodeRng($A, $A)], True);
end;

{ comments are left out, also one that is never ended }
procedure CSSTokenizerTest_CommentToken;
begin
  TestTokens('/*comment*/a', [Ident('a')]);
  TestTokens('/**\2f**//', [Delim('/')]);
  TestTokens('/**y*a*y**/ ', [Whitespace]);
  TestTokens(',/* '#10' :) '#10' */)', [Comma, RightParenthesis]);
  TestTokens(':/*/*/', [Colon]);
  TestTokens('/**/*', [Delim('*')]);
  TestTokens(';/******', [Semicolon]);
end;

procedure RegisterTests;
begin
  TEST('CSSTokenizerTest', 'SingleCharacterTokens', CSSTokenizerTest_SingleCharacterTokens);
  TEST('CSSTokenizerTest', 'MultipleCharacterTokens', CSSTokenizerTest_MultipleCharacterTokens);
  TEST('CSSTokenizerTest', 'DelimiterToken', CSSTokenizerTest_DelimiterToken);
  TEST('CSSTokenizerTest', 'WhitespaceTokens', CSSTokenizerTest_WhitespaceTokens);
  TEST('CSSTokenizerTest', 'Escapes', CSSTokenizerTest_Escapes);
  TEST('CSSTokenizerTest', 'IdentToken', CSSTokenizerTest_IdentToken);
  TEST('CSSTokenizerTest', 'FunctionToken', CSSTokenizerTest_FunctionToken);
  TEST('CSSTokenizerTest', 'AtKeywordToken', CSSTokenizerTest_AtKeywordToken);
  TEST('CSSTokenizerTest', 'UrlToken', CSSTokenizerTest_UrlToken);
  TEST('CSSTokenizerTest', 'StringToken', CSSTokenizerTest_StringToken);
  TEST('CSSTokenizerTest', 'HashToken', CSSTokenizerTest_HashToken);
  TEST('CSSTokenizerTest', 'NumberToken', CSSTokenizerTest_NumberToken);
  TEST('CSSTokenizerTest', 'DimensionToken', CSSTokenizerTest_DimensionToken);
  TEST('CSSTokenizerTest', 'PercentageToken', CSSTokenizerTest_PercentageToken);
  TEST('CSSTokenizerTest', 'UnicodeRangeToken', CSSTokenizerTest_UnicodeRangeToken);
  TEST('CSSTokenizerTest', 'CommentToken', CSSTokenizerTest_CommentToken);
end;

end.
