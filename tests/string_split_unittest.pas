{ string_split_unittest - tests of base.strings.string_split. Ported from
  base/strings/string_split_unittest.cc, Chromium 150.0.7871.323. Copyright
  2012 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  The original runs the tests of keys and values once with copies and once
  with views. Here each does both. UTF16 is not the original's. }
unit string_split_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_split, base.strings.string_util, base.strings.string_view, blaise.testing;

{ characters that mean something in other places, but nothing here }
const
  kDifficult = 'a ?!@#$%^&*()_+:/{}\'#9#10'b';

{ the parts with | between and < > around, so that none at all differs from an
  empty one }
function Shown(const Parts: TStringArray): RawByteString; overload;
var I: SizeInt;
begin
  Result := '<';
  for I := 0 to High(Parts) do
  begin
    if I > 0 then Result := Result + '|';
    Result := Result + Parts[I];
  end;
  Result := Result + '>';
  if Length(Parts) = 0 then Result := 'none';
end;

{ parts that point into the text, instead of copies }
function Shown(const Parts: TStringViewArray): RawByteString; overload;
var Copies: TStringArray; I: SizeInt;
begin
  Copies := nil;
  SetLength(Copies, Length(Parts));
  for I := 0 to High(Parts) do Copies[I] := Parts[I].ToString;
  Result := Shown(Copies);
end;

{ --- keys and values --- }

{ a key and its value follow each other in Wanted }
procedure ExpectPairs(const Wanted: array of RawByteString; const Copies: TStringPairs;
  const Views: TStringViewPairs);
var I: SizeInt;
begin
  EXPECT_EQ(Length(Wanted) div 2, Length(Copies), 'number of copies');
  EXPECT_EQ(Length(Wanted) div 2, Length(Views), 'number of views');
  if (Length(Copies) <> Length(Wanted) div 2) or (Length(Views) <> Length(Copies)) then Exit;
  { both ways must find the same }
  for I := 0 to High(Copies) do
  begin
    EXPECT_EQ(Wanted[2 * I], Copies[I].First);
    EXPECT_EQ(Wanted[2 * I + 1], Copies[I].Second);
    EXPECT_EQ(Wanted[2 * I], Views[I].First);
    EXPECT_EQ(Wanted[2 * I + 1], Views[I].Second);
  end;
end;

{ the pairs are divided by a text }
procedure CheckSubstr(const Input: RawByteString; KeyValue: AnsiChar; const PairDelimiter: RawByteString;
  Succeeds: Boolean; const Wanted: array of RawByteString);
var Copies: TStringPairs; Views: TStringViewPairs;
begin
  EXPECT_EQ(Succeeds, SplitStringIntoKeyValuePairsUsingSubstr(SV(Input), KeyValue, SV(PairDelimiter), Copies));
  EXPECT_EQ(Succeeds, SplitStringIntoKeyValueViewPairsUsingSubstr(SV(Input), KeyValue, SV(PairDelimiter), Views));
  ExpectPairs(Wanted, Copies, Views);
end;

{ the pairs are divided by one character }
procedure Check(const Input: RawByteString; KeyValue, PairDelimiter: AnsiChar; Succeeds: Boolean;
  const Wanted: array of RawByteString);
var Copies: TStringPairs; Views: TStringViewPairs;
begin
  EXPECT_EQ(Succeeds, SplitStringIntoKeyValuePairs(SV(Input), KeyValue, PairDelimiter, Copies));
  EXPECT_EQ(Succeeds, SplitStringIntoKeyValueViewPairs(SV(Input), KeyValue, PairDelimiter, Views));
  ExpectPairs(Wanted, Copies, Views);
end;

procedure Substr_EmptyString;
begin
  CheckSubstr('', ':', ',', True, []);
end;

{ a part without a value is wrong, but the others are found }
procedure Substr_MissingKeyValueDelimiter;
begin
  CheckSubstr('key1,,key2:value2', ':', ',,', False, ['', '', 'key2', 'value2']);
end;

{ the whole rest is the value }
procedure Substr_MissingKeyValuePairDelimiter;
begin
  CheckSubstr('key1:value1,,key3:value3', ':', ',,,', True, ['key1', 'value1,,key3:value3']);
end;

{ blanks stay, as nobody asked to remove them }
procedure Substr_UntrimmedWhitespace;
begin
  CheckSubstr('key1 : value1', ':', ',', True, ['key1 ', ' value1']);
end;

{ only the separators divide }
procedure Substr_OnlySplitAtGivenSeparator;
const A = kDifficult;
begin
  CheckSubstr(A + 'X' + A + 'XY' + A + 'YX' + A, 'X', 'XY', True, [A, A, A + 'Y', A]);
end;

procedure EmptyString;
begin
  Check('', ':', ',', True, []);
end;

procedure MissingKeyValueDelimiter;
begin
  Check('key1,key2:value2', ':', ',', False, ['', '', 'key2', 'value2']);
end;

{ an empty key is allowed }
procedure EmptyKeyWithKeyValueDelimiter;
begin
  Check(':value1,key2:value2', ':', ',', True, ['', 'value1', 'key2', 'value2']);
end;

{ nothing before the first, nothing after the last }
procedure TrailingAndLeadingPairDelimiter;
begin
  Check(',key1:value1,key2:value2,', ':', ',', True, ['key1', 'value1', 'key2', 'value2']);
end;

{ pairs of nothing are left out }
procedure EmptyPair;
begin
  Check('key1:value1,,key3:value3', ':', ',', True, ['key1', 'value1', 'key3', 'value3']);
end;

{ an empty value is wrong }
procedure EmptyValue;
begin
  Check('key1:,key2:value2', ':', ',', False, ['key1', '', 'key2', 'value2']);
end;

procedure UntrimmedWhitespace;
begin
  Check('key1 : value1', ':', ',', True, ['key1 ', ' value1']);
end;

{ blanks around a pair are removed, but not those within it }
procedure TrimmedWhitespace;
begin
  Check('key1:value1 , key2:value2', ':', ',', True, ['key1', 'value1', 'key2', 'value2']);
end;

{ several in a row count as one }
procedure MultipleKeyValueDelimiters;
begin
  Check('key1:::value1,key2:value2', ':', ',', True, ['key1', 'value1', 'key2', 'value2']);
end;

procedure OnlySplitAtGivenSeparator;
const A = kDifficult;
begin
  Check(A + 'X' + A + 'Y' + A + 'X' + A, 'X', 'Y', True, [A, A, A, A]);
end;

{ only the first one divides the key from the value }
procedure DelimiterInValue;
begin
  Check('key1:va:ue1,key2:value2', ':', ',', True, ['key1', 'va:ue1', 'key2', 'value2']);
end;

{ --- by a text --- }

{ divides a text wherever another text stands }
function BySubstr(const Input, Delimiter: RawByteString): RawByteString;
begin
  Result := Shown(SplitStringUsingSubstr(SV(Input), SV(Delimiter), TRIM_WHITESPACE, SPLIT_WANT_ALL));
end;

function PiecesBySubstr(const Input: RawByteString; Whitespace: TWhitespaceHandling = TRIM_WHITESPACE;
  ResultType: TSplitResult = SPLIT_WANT_ALL): RawByteString;
begin
  Result := Shown(SplitStringPieceUsingSubstr(SV(Input), SV('DELIMITER'), Whitespace, ResultType));
end;

{ the separator is a word, at the beginning, in the middle and at the end }
const
  kNoDelimiter = 'alongwordwithnodelimiter';
  kLeading = 'DELIMITERDELIMITERDELIMITERoneDELIMITERtwoDELIMITERthree';
  kConsecutive = 'unoDELIMITERDELIMITERDELIMITERdosDELIMITERtresDELIMITERDELIMITERcuatro';
  kTrailing = 'unDELIMITERdeuxDELIMITERtroisDELIMITERquatreDELIMITERDELIMITERDELIMITER';
  kBlanks = 'un DELIMITERdeux'#9'DELIMITERtrois'#10'DELIMITERquatre';
  kEmptyEnd = 'unDELIMITERdeuxDELIMITERtroisDELIMITERDELIMITER';

{ nothing is still one empty part }
procedure Text_EmptyString;
begin
  EXPECT_EQ('<>', BySubstr('', 'DELIMITER'));
end;

{ without a separator there is one part }
procedure Text_EmptyDelimiter;
begin
  EXPECT_EQ('<TEST>', BySubstr('TEST', ''));
end;

procedure Text_StringWithNoDelimiter;
begin
  EXPECT_EQ('<alongwordwithnodelimiter>', BySubstr(kNoDelimiter, 'DELIMITER'));
end;

{ empty parts are kept }
procedure Text_LeadingDelimitersSkipped;
begin
  EXPECT_EQ('<|||one|two|three>', BySubstr(kLeading, 'DELIMITER'));
end;

procedure Text_ConsecutiveDelimitersSkipped;
begin
  EXPECT_EQ('<uno|||dos|tres||cuatro>', BySubstr(kConsecutive, 'DELIMITER'));
end;

procedure Text_TrailingDelimitersSkipped;
begin
  EXPECT_EQ('<un|deux|trois|quatre|||>', BySubstr(kTrailing, 'DELIMITER'));
end;

{ the same with parts that point into the text }
procedure Piece_StringWithNoDelimiter;
begin
  EXPECT_EQ('<alongwordwithnodelimiter>', PiecesBySubstr(kNoDelimiter));
end;

procedure Piece_LeadingDelimitersSkipped;
begin
  EXPECT_EQ('<|||one|two|three>', PiecesBySubstr(kLeading));
end;

procedure Piece_ConsecutiveDelimitersSkipped;
begin
  EXPECT_EQ('<uno|||dos|tres||cuatro>', PiecesBySubstr(kConsecutive));
end;

procedure Piece_TrailingDelimitersSkipped;
begin
  EXPECT_EQ('<un|deux|trois|quatre|||>', PiecesBySubstr(kTrailing));
end;

{ blanks at the ends of the parts stay }
procedure Piece_KeepWhitespace;
begin
  EXPECT_EQ('<un |deux'#9'|trois'#10'|quatre>', PiecesBySubstr(kBlanks, KEEP_WHITESPACE));
end;

{ or are removed }
procedure Piece_TrimWhitespace;
begin
  EXPECT_EQ('<un|deux|trois|quatre>', PiecesBySubstr(kBlanks));
end;

procedure Piece_SplitWantAll;
begin
  EXPECT_EQ('<un|deux|trois||>', PiecesBySubstr(kEmptyEnd));
end;

{ or empty parts are left out }
procedure Piece_SplitWantNonEmpty;
begin
  EXPECT_EQ('<un|deux|trois>', PiecesBySubstr(kEmptyEnd, TRIM_WHITESPACE, SPLIT_WANT_NONEMPTY));
end;

{ --- by characters --- }

{ divides wherever one of these characters stands }
function Split(const Input, Separators: RawByteString; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): RawByteString;
begin
  Result := Shown(SplitString(SV(Input), SV(Separators), Whitespace, ResultType));
end;

{ an empty text has no parts }
procedure SplitString_Basics;
begin
  EXPECT_EQ('none', Split('', ',:;', KEEP_WHITESPACE, SPLIT_WANT_ALL));
  { no separators }
  EXPECT_EQ('<hello, world>', Split('hello, world', '', KEEP_WHITESPACE, SPLIT_WANT_ALL));
  { any of them }
  EXPECT_EQ('<||||||>', Split('::,,;;', ',:;', KEEP_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('<red|green|blue>', Split('red, green; blue:', ',:;', TRIM_WHITESPACE, SPLIT_WANT_NONEMPTY));
  { by rows of blanks }
  EXPECT_EQ('<red|green|blue>', Split('  red green   '#9'blue'#10, ' '#9#10, TRIM_WHITESPACE, SPLIT_WANT_NONEMPTY));
  { by blanks, with what is before the first and after the last }
  EXPECT_EQ('<|red|>', Split(' red ', ' ', TRIM_WHITESPACE, SPLIT_WANT_ALL));
end;

{ a blank is something only as long as blanks are kept }
procedure SplitString_WhitespaceAndResultType;
begin
  EXPECT_EQ('none', Split('', ',', KEEP_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('none', Split('', ',', KEEP_WHITESPACE, SPLIT_WANT_NONEMPTY));
  EXPECT_EQ('<>', Split(' ', ',', TRIM_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('none', Split(' ', ',', TRIM_WHITESPACE, SPLIT_WANT_NONEMPTY));
  EXPECT_EQ('<| |>', Split(', ,', ',', KEEP_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('< >', Split(', ,', ',', KEEP_WHITESPACE, SPLIT_WANT_NONEMPTY));
  EXPECT_EQ('<||>', Split(', ,', ',', TRIM_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('none', Split(', ,', ',', TRIM_WHITESPACE, SPLIT_WANT_NONEMPTY));
end;

{ the separator can be a blank itself }
procedure StringSplitKeepWhitespace;
begin
  EXPECT_EQ('<   >', Split('   ', '*', KEEP_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('<|  |a| >', Split(#9'  '#9'a'#9' ', #9, KEEP_WHITESPACE, SPLIT_WANT_ALL));
  EXPECT_EQ('<'#9'a'#9'|b'#9'cc>', Split(#9'a'#9#10'b'#9'cc', #10, KEEP_WHITESPACE, SPLIT_WANT_ALL));
end;

{ words with any blanks between them }
procedure SplitStringAlongWhitespace;
const
  kData: array[0..12, 0..1] of PAnsiChar = (
    ('a', '<a>'), (' ', 'none'), (' a', '<a>'), (' ab ', '<ab>'), (' ab c', '<ab|c>'), (' ab c ', '<ab|c>'),
    (' ab cd', '<ab|cd>'), (' ab cd ', '<ab|cd>'), (' '#9'a'#9, '<a>'), (' b'#9'a'#9, '<b|a>'),
    (' b'#9'at', '<b|at>'), ('b'#9'at', '<b|at>'), ('b'#9' at', '<b|at>'));
var I: LongInt;
begin
  for I := 0 to High(kData) do
    EXPECT_EQ(RawByteString(kData[I, 1]),
      Split(kData[I, 0], kWhitespaceASCII, KEEP_WHITESPACE, SPLIT_WANT_NONEMPTY), kData[I, 0]);
end;

{ at the character 0, which is a character like others here }
function PiecesByNull(const Input: RawByteString; ResultType: TSplitResult): RawByteString;
begin
  Result := Shown(SplitStringPiece(SV(Input), SV(#0), KEEP_WHITESPACE, ResultType));
end;

procedure NullSeparatorWantNonEmpty;
begin
  EXPECT_EQ('<a>', PiecesByNull('a', SPLIT_WANT_NONEMPTY));
  EXPECT_EQ('<a>', PiecesByNull('a'#0, SPLIT_WANT_NONEMPTY));
  EXPECT_EQ('<a|a>', PiecesByNull('a'#0'a', SPLIT_WANT_NONEMPTY));
  EXPECT_EQ('<a|a>', PiecesByNull(#0'a'#0#0'a'#0, SPLIT_WANT_NONEMPTY));
end;

procedure NullSeparatorWantAll;
begin
  EXPECT_EQ('<a>', PiecesByNull('a', SPLIT_WANT_ALL));
  EXPECT_EQ('<a|>', PiecesByNull('a'#0, SPLIT_WANT_ALL));
  EXPECT_EQ('<a|a>', PiecesByNull('a'#0'a', SPLIT_WANT_ALL));
  EXPECT_EQ('<|a||a|>', PiecesByNull(#0'a'#0#0'a'#0, SPLIT_WANT_ALL));
end;

{ --- once --- }

{ with one separator or with several }
type
  TOnceByChar = function(const Input: TStringView; Separator: AnsiChar; var First, Second: TStringView): Boolean;
  TOnceByAny = function(const Input, Separators: TStringView; var First, Second: TStringView): Boolean;

{ what is before it and what is behind it }
function Halves(Found: Boolean; const First, Second: TStringView): RawByteString;
begin
  if Found then Result := First.ToString + '|' + Second.ToString else Result := 'none';
end;

procedure CheckOnce(ByChar: TOnceByChar; ByAny: TOnceByAny; const Middle, ColonFirst, EqualsFirst: RawByteString);

  function One(const Input: RawByteString): RawByteString;
  var A, B: TStringView; Found: Boolean;
  begin
    Found := ByChar(SV(Input), ':', A, B);
    Result := Halves(Found, A, B);
  end;

  function Any(const Input, Separators: RawByteString): RawByteString;
  var A, B: TStringView; Found: Boolean;
  begin
    Found := ByAny(SV(Input), SV(Separators), A, B);
    Result := Halves(Found, A, B);
  end;

const kSeparators: array[0..2] of RawByteString = (':', ':=', '=:');
var I: LongInt;
begin
  { without separators there is no place to divide }
  EXPECT_EQ('none', Any('', ''));
  EXPECT_EQ('none', Any('a', ''));
  EXPECT_EQ('none', Any('ab', ''));
  EXPECT_EQ(Middle, One('a:b:c'));
  EXPECT_EQ('a|', One('a:'));
  EXPECT_EQ('|b', One(':b'));
  { one of several, whichever place it has among them }
  for I := 0 to High(kSeparators) do
  begin
    EXPECT_EQ(Middle, Any('a:b:c', kSeparators[I]));
    EXPECT_EQ('a|', Any('a:', kSeparators[I]));
    EXPECT_EQ('|b', Any(':b', kSeparators[I]));
  end;
  { both are there: their place in the input counts }
  for I := 1 to 2 do
  begin
    EXPECT_EQ(ColonFirst, Any('a:b=c', kSeparators[I]));
    EXPECT_EQ(EqualsFirst, Any('a=b:c', kSeparators[I]));
  end;
end;

procedure SplitStringOnce_;
begin
  CheckOnce(SplitStringOnce, SplitStringOnce, 'a|b:c', 'a|b=c', 'a|b:c');
end;

{ the last one counts here }
procedure RSplitStringOnce_;
begin
  CheckOnce(RSplitStringOnce, RSplitStringOnce, 'a:b|c', 'a:b|c', 'a=b|c');
end;

{ with 16 bits, where there are more kinds of blanks }
procedure UTF16;
var Parts: TStringArray16; Pieces: TStringViewArray16;
begin
  { U+3000 is a blank, U+4E00 and the like are not }
  Parts := SplitString(u(#$4E00#$3000','#$3000#$4E8C';'), u(';,'), TRIM_WHITESPACE, SPLIT_WANT_ALL);
  EXPECT_EQ(3, Length(Parts));
  if Length(Parts) <> 3 then Exit;
  EXPECT_EQ(UnicodeString(#$4E00), Parts[0]);
  EXPECT_EQ(UnicodeString(#$4E8C), Parts[1]);
  EXPECT_EQ(UnicodeString(''), Parts[2]);
  Pieces := SplitStringPieceUsingSubstr(u('1'#13#10'2'#10#13#10), u(#13#10), KEEP_WHITESPACE, SPLIT_WANT_NONEMPTY);
  EXPECT_EQ(2, Length(Pieces));
  if Length(Pieces) <> 2 then Exit;
  EXPECT_EQ(u('1'), Pieces[0]);
  EXPECT_EQ(u('2'#10), Pieces[1]);
end;

procedure RegisterTests;
const
  KV = 'SplitStringIntoKeyValuePairsTest';
  KVS = 'SplitStringIntoKeyValuePairsUsingSubstrTest';
  S = 'SplitStringUsingSubstrTest';
  P = 'SplitStringPieceUsingSubstrTest';
begin
  TEST(KVS, 'EmptyString', Substr_EmptyString);
  TEST(KVS, 'MissingKeyValueDelimiter', Substr_MissingKeyValueDelimiter);
  TEST(KVS, 'MissingKeyValuePairDelimiter', Substr_MissingKeyValuePairDelimiter);
  TEST(KVS, 'UntrimmedWhitespace', Substr_UntrimmedWhitespace);
  TEST(KVS, 'OnlySplitAtGivenSeparator', Substr_OnlySplitAtGivenSeparator);
  TEST(KV, 'EmptyString', EmptyString);
  TEST(KV, 'MissingKeyValueDelimiter', MissingKeyValueDelimiter);
  TEST(KV, 'EmptyKeyWithKeyValueDelimiter', EmptyKeyWithKeyValueDelimiter);
  TEST(KV, 'TrailingAndLeadingPairDelimiter', TrailingAndLeadingPairDelimiter);
  TEST(KV, 'EmptyPair', EmptyPair);
  TEST(KV, 'EmptyValue', EmptyValue);
  TEST(KV, 'UntrimmedWhitespace', UntrimmedWhitespace);
  TEST(KV, 'TrimmedWhitespace', TrimmedWhitespace);
  TEST(KV, 'MultipleKeyValueDelimiters', MultipleKeyValueDelimiters);
  TEST(KV, 'OnlySplitAtGivenSeparator', OnlySplitAtGivenSeparator);
  TEST(KV, 'DelimiterInValue', DelimiterInValue);
  TEST(S, 'EmptyString', Text_EmptyString);
  TEST(S, 'EmptyDelimiter', Text_EmptyDelimiter);
  TEST('StringUtilTest', 'SplitString_Basics', SplitString_Basics);
  TEST('StringUtilTest', 'SplitString_WhitespaceAndResultType', SplitString_WhitespaceAndResultType);
  TEST(S, 'StringWithNoDelimiter', Text_StringWithNoDelimiter);
  TEST(S, 'LeadingDelimitersSkipped', Text_LeadingDelimitersSkipped);
  TEST(S, 'ConsecutiveDelimitersSkipped', Text_ConsecutiveDelimitersSkipped);
  TEST(S, 'TrailingDelimitersSkipped', Text_TrailingDelimitersSkipped);
  TEST(P, 'StringWithNoDelimiter', Piece_StringWithNoDelimiter);
  TEST(P, 'LeadingDelimitersSkipped', Piece_LeadingDelimitersSkipped);
  TEST(P, 'ConsecutiveDelimitersSkipped', Piece_ConsecutiveDelimitersSkipped);
  TEST(P, 'TrailingDelimitersSkipped', Piece_TrailingDelimitersSkipped);
  TEST(P, 'KeepWhitespace', Piece_KeepWhitespace);
  TEST(P, 'TrimWhitespace', Piece_TrimWhitespace);
  TEST(P, 'SplitWantAll', Piece_SplitWantAll);
  TEST(P, 'SplitWantNonEmpty', Piece_SplitWantNonEmpty);
  TEST('StringSplitTest', 'SplitStringOnce', SplitStringOnce_);
  TEST('StringSplitTest', 'RSplitStringOnce', RSplitStringOnce_);
  TEST('StringSplitTest', 'StringSplitKeepWhitespace', StringSplitKeepWhitespace);
  TEST('StringSplitTest', 'SplitStringAlongWhitespace', SplitStringAlongWhitespace);
  TEST('StringSplitTest', 'NullSeparatorWantNonEmpty', NullSeparatorWantNonEmpty);
  TEST('StringSplitTest', 'NullSeparatorWantAll', NullSeparatorWantAll);
  TEST('StringSplitTest', 'UTF16', UTF16);
end;

end.
