{ string_util_unittest - ported from base/strings/string_util_unittest.cc,
  Chromium 150.0.7871.323. The names are the original's.
  Copyright 2011 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  Not ported, because what they test is not (see base.strings.string_util):
  as_wcstr, as_u16cstr, LcpyTest, WprintfFormatPortabilityTest, WriteInto and
  everything with wchar_t. Neither are ReplaceStringPlaceholdersCastToSpan and
  the two ...MovesFromString: Pascal's strings are neither spans nor moved.
  JoinStringInitializerList is the same as JoinStringPiece here. }
unit string_util_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.strings.string_util, base.strings.utf_string_conversions, blaise.testing;

{ a text, where to remove blanks, what is left, and where there were some }
type
  TTrimCase = record
    Input: UnicodeString;
    Positions: TTrimPositions;
    Output: UnicodeString;
    ReturnValue: TTrimPositions;
  end;
  TTrimCaseAscii = record
    Input: RawByteString;
    Positions: TTrimPositions;
    Output: RawByteString;
    ReturnValue: TTrimPositions;
  end;
  { blanks in the middle become one, and if Trim is set those with a new line
    vanish }
  TCollapseCase = record
    Input: UnicodeString;
    Trim: Boolean;
    Output: UnicodeString;
  end;
  TCollapseCaseAscii = record
    Input: RawByteString;
    Trim: Boolean;
    Output: RawByteString;
  end;
  { from an offset on, each text or only the first one }
  TReplaceCase = record
    Str: RawByteString;
    StartOffset: SizeInt;
    FindThis, ReplaceWith, Expected: RawByteString;
  end;
  { each of these characters }
  TReplaceCharsCase = record
    Input, ReplaceChars, ReplaceWith, Output: RawByteString;
    Result_: Boolean;
  end;

const
  { also the blanks that only Unicode has }
  TrimCases: array[0..9] of TTrimCase = (
    (Input: ' Google Video '; Positions: TRIM_LEADING; Output: 'Google Video '; ReturnValue: TRIM_LEADING),
    (Input: ' Google Video '; Positions: TRIM_TRAILING; Output: ' Google Video'; ReturnValue: TRIM_TRAILING),
    (Input: ' Google Video '; Positions: TRIM_ALL; Output: 'Google Video'; ReturnValue: TRIM_ALL),
    (Input: 'Google Video'; Positions: TRIM_ALL; Output: 'Google Video'; ReturnValue: TRIM_NONE),
    (Input: ''; Positions: TRIM_ALL; Output: ''; ReturnValue: TRIM_NONE),
    (Input: '  '; Positions: TRIM_LEADING; Output: ''; ReturnValue: TRIM_LEADING),
    (Input: '  '; Positions: TRIM_TRAILING; Output: ''; ReturnValue: TRIM_TRAILING),
    (Input: '  '; Positions: TRIM_ALL; Output: ''; ReturnValue: TRIM_ALL),
    (Input: #9#13'Test String'#10; Positions: TRIM_ALL; Output: 'Test String'; ReturnValue: TRIM_ALL),
    (Input: #$2002'Test String'#$00A0#$3000; Positions: TRIM_ALL; Output: 'Test String'; ReturnValue: TRIM_ALL));

  TrimCasesAscii: array[0..8] of TTrimCaseAscii = (
    (Input: ' Google Video '; Positions: TRIM_LEADING; Output: 'Google Video '; ReturnValue: TRIM_LEADING),
    (Input: ' Google Video '; Positions: TRIM_TRAILING; Output: ' Google Video'; ReturnValue: TRIM_TRAILING),
    (Input: ' Google Video '; Positions: TRIM_ALL; Output: 'Google Video'; ReturnValue: TRIM_ALL),
    (Input: 'Google Video'; Positions: TRIM_ALL; Output: 'Google Video'; ReturnValue: TRIM_NONE),
    (Input: ''; Positions: TRIM_ALL; Output: ''; ReturnValue: TRIM_NONE),
    (Input: '  '; Positions: TRIM_LEADING; Output: ''; ReturnValue: TRIM_LEADING),
    (Input: '  '; Positions: TRIM_TRAILING; Output: ''; ReturnValue: TRIM_TRAILING),
    (Input: '  '; Positions: TRIM_ALL; Output: ''; ReturnValue: TRIM_ALL),
    (Input: #9#13'Test String'#10; Positions: TRIM_ALL; Output: 'Test String'; ReturnValue: TRIM_ALL));

  { rows of blanks }
  CollapseCases: array[0..18] of TCollapseCase = (
    (Input: ' Google Video '; Trim: false; Output: 'Google Video'),
    (Input: 'Google Video'; Trim: false; Output: 'Google Video'),
    (Input: ''; Trim: false; Output: ''),
    (Input: '  '; Trim: false; Output: ''),
    (Input: #9#13'Test String'#10; Trim: false; Output: 'Test String'),
    (Input: #$2002'Test String'#$00A0#$3000; Trim: false; Output: 'Test String'),
    (Input: '    Test     '#10'  '#9' String    '; Trim: false; Output: 'Test String'),
    (Input: #$2002'Test'#$1680' '#$2028' '#9'String'#$00A0#$3000; Trim: false; Output: 'Test String'),
    (Input: '   Test String'; Trim: false; Output: 'Test String'),
    (Input: 'Test String    '; Trim: false; Output: 'Test String'),
    (Input: 'Test String'; Trim: false; Output: 'Test String'),
    (Input: ''; Trim: true; Output: ''),
    (Input: #10; Trim: true; Output: ''),
    (Input: '  '#13'  '; Trim: true; Output: ''),
    (Input: #10'Foo'; Trim: true; Output: 'Foo'),
    (Input: #13'  Foo  '; Trim: true; Output: 'Foo'),
    (Input: ' Foo bar '; Trim: true; Output: 'Foo bar'),
    (Input: '  '#9'Foo  bar  '#10; Trim: true; Output: 'Foo bar'),
    (Input: ' a '#13' b'#10' c '#13#10' d '#9#13'e '#9' f '#10' '; Trim: true; Output: 'abcde f'));

  { here the bytes above 127 are no blanks }
  CollapseCasesAscii: array[0..17] of TCollapseCaseAscii = (
    (Input: ' Google Video '; Trim: false; Output: 'Google Video'),
    (Input: 'Google Video'; Trim: false; Output: 'Google Video'),
    (Input: ''; Trim: false; Output: ''),
    (Input: '  '; Trim: false; Output: ''),
    (Input: #9#13'Test String'#10; Trim: false; Output: 'Test String'),
    (Input: '    Test     '#10'  '#9' String    '; Trim: false; Output: 'Test String'),
    (Input: '   Test String'; Trim: false; Output: 'Test String'),
    (Input: 'Test String    '; Trim: false; Output: 'Test String'),
    (Input: 'Test String'; Trim: false; Output: 'Test String'),
    (Input: ''; Trim: true; Output: ''),
    (Input: #10; Trim: true; Output: ''),
    (Input: '  '#13'  '; Trim: true; Output: ''),
    (Input: #10'Foo'; Trim: true; Output: 'Foo'),
    (Input: #13'  Foo  '; Trim: true; Output: 'Foo'),
    (Input: ' Foo bar '; Trim: true; Output: 'Foo bar'),
    (Input: 'Foo'#$C2#$A0'bar'; Trim: true; Output: 'Foo'#$C2#$A0'bar'),
    (Input: '  '#9'Foo  bar  '#10; Trim: true; Output: 'Foo bar'),
    (Input: ' a '#13' b'#10' c '#13#10' d '#9#13'e '#9' f '#10' '; Trim: true; Output: 'abcde f'));

  { nothing to look for changes nothing; found places do not lie upon each
    other }
  ReplaceCases: array[0..23] of TReplaceCase = (
    (Str: 'aaa'; StartOffset: 0; FindThis: ''; ReplaceWith: 'b'; Expected: 'aaa'),
    (Str: 'aaa'; StartOffset: 1; FindThis: ''; ReplaceWith: 'b'; Expected: 'aaa'),
    (Str: 'aaa'; StartOffset: 0; FindThis: 'a'; ReplaceWith: 'b'; Expected: 'bbb'),
    (Str: 'aaa'; StartOffset: 0; FindThis: 'aa'; ReplaceWith: 'b'; Expected: 'ba'),
    (Str: 'aaa'; StartOffset: 0; FindThis: 'aa'; ReplaceWith: 'bbb'; Expected: 'bbba'),
    (Str: 'aaaaa'; StartOffset: 0; FindThis: 'aa'; ReplaceWith: 'b'; Expected: 'bba'),
    (Str: 'ababaaababa'; StartOffset: 0; FindThis: 'aba'; ReplaceWith: ''; Expected: 'baaba'),
    (Str: 'ababaaababa'; StartOffset: 0; FindThis: 'aba'; ReplaceWith: '_'; Expected: '_baa_ba'),
    (Str: 'ababaaababa'; StartOffset: 0; FindThis: 'aba'; ReplaceWith: '__'; Expected: '__baa__ba'),
    (Str: 'ababaaababa'; StartOffset: 0; FindThis: 'aba'; ReplaceWith: '___'; Expected: '___baa___ba'),
    (Str: 'ababaaababa'; StartOffset: 0; FindThis: 'aba'; ReplaceWith: '____'; Expected: '____baa____ba'),
    (Str: 'ababaaababa'; StartOffset: 0; FindThis: 'aba'; ReplaceWith: '_____'; Expected: '_____baa_____ba'),
    (Str: 'abb'; StartOffset: 0; FindThis: 'ab'; ReplaceWith: 'a'; Expected: 'ab'),
    (Str: 'Removing some substrings inging'; StartOffset: 0; FindThis: 'ing'; ReplaceWith: ''; Expected: 'Remov some substrs '),
    (Str: 'Not found'; StartOffset: 0; FindThis: 'x'; ReplaceWith: '0'; Expected: 'Not found'),
    (Str: 'Not found again'; StartOffset: 5; FindThis: 'x'; ReplaceWith: '0'; Expected: 'Not found again'),
    (Str: ' Making it much longer '; StartOffset: 0; FindThis: ' '; ReplaceWith: 'Four score and seven years ago'; Expected: 'Four score and seven years agoMakingFour score and seven years agoitFour score and seven years agomuchFour score and seven years agolongerFour score and seven years ago'),
    (Str: ' Making it much much much much shorter '; StartOffset: 0; FindThis: 'Making it much much much much shorter'; ReplaceWith: ''; Expected: '  '),
    (Str: 'so much much much much much very much much much shorter'; StartOffset: 0; FindThis: 'much '; ReplaceWith: ''; Expected: 'so very shorter'),
    (Str: 'Invalid offset'; StartOffset: 9999; FindThis: 't'; ReplaceWith: 'foobar'; Expected: 'Invalid offset'),
    (Str: 'Replace me only me once'; StartOffset: 9; FindThis: 'me '; ReplaceWith: ''; Expected: 'Replace me only once'),
    (Str: 'abababab'; StartOffset: 2; FindThis: 'ab'; ReplaceWith: 'c'; Expected: 'abccc'),
    (Str: 'abababab'; StartOffset: 1; FindThis: 'ab'; ReplaceWith: 'c'; Expected: 'abccc'),
    (Str: 'abababab'; StartOffset: 1; FindThis: 'aba'; ReplaceWith: 'c'; Expected: 'abcbab'));

  { only the first one after the offset }
  ReplaceFirstCases: array[0..8] of TReplaceCase = (
    (Str: 'aaa'; StartOffset: 0; FindThis: 'a'; ReplaceWith: 'b'; Expected: 'baa'),
    (Str: 'abb'; StartOffset: 0; FindThis: 'ab'; ReplaceWith: 'a'; Expected: 'ab'),
    (Str: 'Removing some substrings inging'; StartOffset: 0; FindThis: 'ing'; ReplaceWith: ''; Expected: 'Remov some substrings inging'),
    (Str: 'Not found'; StartOffset: 0; FindThis: 'x'; ReplaceWith: '0'; Expected: 'Not found'),
    (Str: 'Not found again'; StartOffset: 5; FindThis: 'x'; ReplaceWith: '0'; Expected: 'Not found again'),
    (Str: ' Making it much longer '; StartOffset: 0; FindThis: ' '; ReplaceWith: 'Four score and seven years ago'; Expected: 'Four score and seven years agoMaking it much longer '),
    (Str: 'Invalid offset'; StartOffset: 9999; FindThis: 't'; ReplaceWith: 'foobar'; Expected: 'Invalid offset'),
    (Str: 'Replace me only me once'; StartOffset: 4; FindThis: 'me '; ReplaceWith: ''; Expected: 'Replace only me once'),
    (Str: 'abababab'; StartOffset: 2; FindThis: 'ab'; ReplaceWith: 'c'; Expected: 'abcabab'));

  { the result says whether something was replaced }
  ReplaceCharsCases: array[0..27] of TReplaceCharsCase = (
    (Input: ''; ReplaceChars: ''; ReplaceWith: ''; Output: ''; Result_: false),
    (Input: 't'; ReplaceChars: 't'; ReplaceWith: 't'; Output: 't'; Result_: true),
    (Input: 'a'; ReplaceChars: 'b'; ReplaceWith: 'c'; Output: 'a'; Result_: false),
    (Input: 'b'; ReplaceChars: 'b'; ReplaceWith: 'c'; Output: 'c'; Result_: true),
    (Input: 'bob'; ReplaceChars: 'b'; ReplaceWith: 'p'; Output: 'pop'; Result_: true),
    (Input: 'bob'; ReplaceChars: 'o'; ReplaceWith: 'i'; Output: 'bib'; Result_: true),
    (Input: 'test'; ReplaceChars: ''; ReplaceWith: ''; Output: 'test'; Result_: false),
    (Input: 'test'; ReplaceChars: ''; ReplaceWith: '!'; Output: 'test'; Result_: false),
    (Input: 'test'; ReplaceChars: 'z'; ReplaceWith: '!'; Output: 'test'; Result_: false),
    (Input: 'test'; ReplaceChars: 'e'; ReplaceWith: '!'; Output: 't!st'; Result_: true),
    (Input: 'test'; ReplaceChars: 'e'; ReplaceWith: '!?'; Output: 't!?st'; Result_: true),
    (Input: 'test'; ReplaceChars: 'ez'; ReplaceWith: '!'; Output: 't!st'; Result_: true),
    (Input: 'test'; ReplaceChars: 'zed'; ReplaceWith: '!?'; Output: 't!?st'; Result_: true),
    (Input: 'test'; ReplaceChars: 't'; ReplaceWith: '!?'; Output: '!?es!?'; Result_: true),
    (Input: 'test'; ReplaceChars: 'et'; ReplaceWith: '!>'; Output: '!>!>s!>'; Result_: true),
    (Input: 'test'; ReplaceChars: 'zest'; ReplaceWith: '!'; Output: '!!!!'; Result_: true),
    (Input: 'test'; ReplaceChars: 'szt'; ReplaceWith: '!'; Output: '!e!!'; Result_: true),
    (Input: 'test'; ReplaceChars: 't'; ReplaceWith: 'test'; Output: 'testestest'; Result_: true),
    (Input: 'tetst'; ReplaceChars: 't'; ReplaceWith: 'test'; Output: 'testeteststest'; Result_: true),
    (Input: 'ttttttt'; ReplaceChars: 't'; ReplaceWith: '-'; Output: '-------'; Result_: true),
    (Input: 'aAaAaAAaAAa'; ReplaceChars: 'A'; ReplaceWith: ''; Output: 'aaaaa'; Result_: true),
    (Input: 'xxxxxxxxxx'; ReplaceChars: 'x'; ReplaceWith: ''; Output: ''; Result_: true),
    (Input: 'xxxxxxxxxx'; ReplaceChars: 'x'; ReplaceWith: 'x'; Output: 'xxxxxxxxxx'; Result_: true),
    (Input: 'xxxxxxxxxx'; ReplaceChars: 'x'; ReplaceWith: 'y-'; Output: 'y-y-y-y-y-y-y-y-y-y-'; Result_: true),
    (Input: 'xxxxxxxxxx'; ReplaceChars: 'x'; ReplaceWith: 'xy'; Output: 'xyxyxyxyxyxyxyxyxyxy'; Result_: true),
    (Input: 'xxxxxxxxxx'; ReplaceChars: 'x'; ReplaceWith: 'zyx'; Output: 'zyxzyxzyxzyxzyxzyxzyxzyxzyxzyx'; Result_: true),
    (Input: 'xaxxaxxxaxxxax'; ReplaceChars: 'x'; ReplaceWith: 'xy'; Output: 'xyaxyxyaxyxyxyaxyxyxyaxy'; Result_: true),
    (Input: '-xaxxaxxxaxxxax-'; ReplaceChars: 'x'; ReplaceWith: 'xy'; Output: '-xyaxyxyaxyxyxyaxyxyxyaxy-'; Result_: true));

type
  { one of the two functions that look at UTF-8 }
  TTestFunction = function(const Str: TStringView): Boolean;

{ so that the kinds can be compared }
procedure EXPECT_EQ(Wanted, Got: TTrimPositions); overload;
begin
  EXPECT_EQ(Ord(Wanted), Ord(Got));
end;

{ characters of one to four bytes, also 0 }
procedure TestStructurallyValidUtf8(fn: TTestFunction);
begin
  EXPECT_TRUE(fn(SV('abc')));
  EXPECT_TRUE(fn(SV(#$C2#$81)));
  EXPECT_TRUE(fn(SV(#$E1#$80#$BF)));
  EXPECT_TRUE(fn(SV(#$F1#$80#$A0#$BF)));
  EXPECT_TRUE(fn(SV(#$F1#$80#$A0#$BF)));
  EXPECT_TRUE(fn(SV('a'#$C2#$81#$E1#$80#$BF#$F1#$80#$A0#$BF)));
  EXPECT_TRUE(fn(SV(#$EF#$BB#$BF'abc')));
  EXPECT_TRUE(fn(SV('embedded'#0'null')));
end;

{ longer than needed, halves of pairs, too large, or not UTF-8 at all }
procedure TestStructurallyInvalidUtf8(fn: TTestFunction);
begin
  EXPECT_FALSE(fn(SV(#$F0#$8F#$BF#$BE)));
  EXPECT_FALSE(fn(SV(#$ED#$A0#$80#$ED#$BF#$BF)));
  EXPECT_FALSE(fn(SV(#$ED#$A0#$8F)));
  EXPECT_FALSE(fn(SV(#$ED#$BF#$BF)));
  EXPECT_FALSE(fn(SV(#$C0#$80)));
  EXPECT_FALSE(fn(SV(#$C1#$80#$C1#$81)));
  EXPECT_FALSE(fn(SV(#$E0#$80#$80)));
  EXPECT_FALSE(fn(SV(#$E0#$82#$80)));
  EXPECT_FALSE(fn(SV(#$E0#$9F#$BF)));
  EXPECT_FALSE(fn(SV(#$F0#$80#$80#$8D)));
  EXPECT_FALSE(fn(SV(#$F0#$80#$82#$91)));
  EXPECT_FALSE(fn(SV(#$F0#$80#$A0#$80)));
  EXPECT_FALSE(fn(SV(#$F0#$8F#$BB#$BF)));
  EXPECT_FALSE(fn(SV(#$F8#$80#$80#$80#$BF)));
  EXPECT_FALSE(fn(SV(#$FC#$80#$80#$80#$A0#$A5)));
  EXPECT_FALSE(fn(SV(#$F4#$90#$80#$80)));
  EXPECT_FALSE(fn(SV(#$F8#$A0#$BF#$80#$BF)));
  EXPECT_FALSE(fn(SV(#$FC#$9C#$BF#$80#$BF#$80)));
  EXPECT_FALSE(fn(SV(#$FE#$FF)));
  EXPECT_FALSE(fn(SV(#$FF#$FE)));
  EXPECT_FALSE(fn(SV('caf'#$E9)));
  EXPECT_FALSE(fn(SV(#$B0#$A1#$B0#$A2)));
  EXPECT_FALSE(fn(SV(#$A7#$41#$A6#$6E)));
  EXPECT_FALSE(fn(SV(#$93'abc'#$94)));
  EXPECT_FALSE(fn(SV(#$D9#$EE#$E4#$EE)));
  EXPECT_FALSE(fn(SV(#$E3#$E5#$E9#$DC)));
  EXPECT_FALSE(fn(SV(#0#0#$FE#$FF)));
  EXPECT_FALSE(fn(SV(#$FF#$FE#0#0)));
end;

{ characters that are never used; they are right in form, but not wanted
  everywhere }
procedure TestNoncharacters(fn: TTestFunction; expected_result: Boolean);
begin
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$EF#$B7#$90))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$EF#$B7#$9F))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$EF#$B7#$AF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$EF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$EF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F0#$9F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F0#$9F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F0#$AF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F0#$AF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F0#$BF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F0#$BF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$8F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$8F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$9F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$9F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$AF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$AF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$BF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F1#$BF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$8F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$8F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$9F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$9F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$AF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$AF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$BF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F2#$BF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$8F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$8F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$9F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$9F#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$AF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$AF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$BF#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F3#$BF#$BF#$BF))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F4#$8F#$BF#$BE))));
  EXPECT_EQ(Ord(expected_result), Ord(fn(SV(#$F4#$8F#$BF#$BF))));
end;

{ cuts off so that no character is divided }
procedure TestTruncateUTF8ToByteSize;
var ArrayString: RawByteString;
begin
  EXPECT_EQ(SV('tes'), TruncateUTF8ToByteSize(SV('test'), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV('test'), 0));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(''), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(''), 0));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$E1#$80#$BF), 0));
  { longer than the text }
  EXPECT_EQ(SV(#$E1#$80#$BF), TruncateUTF8ToByteSize(SV(#$E1#$80#$BF), npos));
  EXPECT_EQ(SV(#$E1#$80#$BF), TruncateUTF8ToByteSize(SV(#$E1#$80#$BF), 4));
  EXPECT_EQ(SV('ab'), TruncateUTF8ToByteSize(SV('abc'), 2));
  EXPECT_EQ(SV(#$C2#$81), TruncateUTF8ToByteSize(SV(#$C2#$81#$C2#$81), 2));
  { the third byte would be half of a character }
  EXPECT_EQ(SV(#$C2#$81), TruncateUTF8ToByteSize(SV(#$C2#$81#$C2#$81), 3));
  EXPECT_EQ(SV(#$C2#$81#$C2#$81), TruncateUTF8ToByteSize(SV(#$C2#$81#$C2#$81), 4));
  { with characters 0 }
  ArrayString := #0#0#$C2#$81#$C2#$81#0;
  EXPECT_EQ(SV(#0#0#$C2#$81), TruncateUTF8ToByteSize(SV(ArrayString), 4));
  ArrayString := #0#$C2#$81#$C2#$81#0;
  EXPECT_EQ(SV(#0#$C2#$81), TruncateUTF8ToByteSize(SV(ArrayString), 4));
  { what is no UTF-8 at the end is cut off as well }
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$ED#$A0#$80#$ED#$BF#$BF), 6));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$ED#$A0#$8F), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$ED#$BF#$BF), 3));
  EXPECT_EQ(SV(#$E1#$80#$BF), TruncateUTF8ToByteSize(SV(#$E1#$80#$BF), 3));
  EXPECT_EQ(SV(#$F1#$80#$A0#$BF), TruncateUTF8ToByteSize(SV(#$F1#$80#$A0#$BF), 4));
  EXPECT_EQ(SV('a'#$C2#$81#$E1#$80#$BF#$F1#$80#$A0#$BF), TruncateUTF8ToByteSize(SV('a'#$C2#$81#$E1#$80#$BF#$F1#$80#$A0#$BF), 10));
  EXPECT_EQ(SV('a'#$C2#$81#$E1#$80#$BF#$F1'a'), TruncateUTF8ToByteSize(SV('a'#$C2#$81#$E1#$80#$BF#$F1'a'#$80#$A0), 10));
  EXPECT_EQ(SV(#$EF#$BB#$BF'abc'), TruncateUTF8ToByteSize(SV(#$EF#$BB#$BF'abc'), 6));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$C0#$80), 2));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$C1#$80#$C1#$81), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$E0#$80#$80), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$E0#$82#$80), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$E0#$9F#$BF), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F0#$80#$80#$8D), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F0#$80#$82#$91), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F0#$80#$A0#$80), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F0#$8F#$BB#$BF), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F8#$80#$80#$80#$BF), 5));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$FC#$80#$80#$80#$A0#$A5), 6));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F4#$90#$80#$80), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F8#$A0#$BF#$80#$BF), 5));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$FC#$9C#$BF#$80#$BF#$80), 6));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$FE#$FF), 2));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$FF#$FE), 2));
  ArrayString := #0#0#$FE#$FF#0;
  EXPECT_EQ(SV(#0#0), TruncateUTF8ToByteSize(SV(ArrayString), 4));
  ArrayString := #$FF#$FE#0#0;
  EXPECT_EQ(SV(#$FF#$FE#0#0), TruncateUTF8ToByteSize(SV(ArrayString), 4));
  ArrayString := #$FF#0#0#$FE#0;
  EXPECT_EQ(SV(#$FF#0#0), TruncateUTF8ToByteSize(SV(ArrayString), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$EF#$BF#$BE), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F0#$8F#$BF#$BE), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$F3#$BF#$BF#$BF), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$EF#$B7#$90), 3));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$EF#$B7#$AF), 3));
  EXPECT_EQ(SV('caf'), TruncateUTF8ToByteSize(SV('caf'#$E9), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$B0#$A1#$B0#$A2), 4));
  EXPECT_EQ(SV(#$A7#$41#$A6#$6E), TruncateUTF8ToByteSize(SV(#$A7#$41#$A6#$6E), 4));
  EXPECT_EQ(SV(#$A7#$41#$A6#$6E), TruncateUTF8ToByteSize(SV(#$A7#$41#$A6#$6E#$D9#$EE#$E4#$EE), 7));
  EXPECT_EQ(SV(#$93'abc'), TruncateUTF8ToByteSize(SV(#$93'abc'#$94), 5));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$D9#$EE#$E4#$EE), 4));
  EXPECT_EQ(SV(''), TruncateUTF8ToByteSize(SV(#$E3#$E5#$E9#$DC), 4));
end;

{ blanks at the ends }
procedure TestTrimWhitespace;
var Output: UnicodeString; OutputAscii: RawByteString; i: LongInt;
begin
  for i := 0 to High(TrimCases) do
  begin
    EXPECT_EQ(TrimCases[i].ReturnValue, TrimWhitespace(SV(TrimCases[i].Input), TrimCases[i].Positions, Output));
    EXPECT_EQ(TrimCases[i].Output, Output);
  end;
  { into the string that it reads }
  Output := '  This is a test '#13#10;
  EXPECT_EQ(TRIM_ALL, TrimWhitespace(SV(Output), TRIM_ALL, Output));
  EXPECT_EQ(u('This is a test'), Output);
  Output := '  '#13#10;
  EXPECT_EQ(TRIM_ALL, TrimWhitespace(SV(Output), TRIM_ALL, Output));
  EXPECT_EQ(u(''), Output);
  for i := 0 to High(TrimCasesAscii) do
  begin
    EXPECT_EQ(TrimCasesAscii[i].ReturnValue,
      TrimWhitespaceASCII(SV(TrimCasesAscii[i].Input), TrimCasesAscii[i].Positions, OutputAscii));
    EXPECT_EQ(TrimCasesAscii[i].Output, OutputAscii);
  end;
end;

procedure TestCollapseWhitespace;
var i: LongInt;
begin
  for i := 0 to High(CollapseCases) do
    EXPECT_EQ(CollapseCases[i].Output, CollapseWhitespace(SV(CollapseCases[i].Input), CollapseCases[i].Trim));
end;

procedure TestCollapseWhitespaceASCII;
var i: LongInt;
begin
  for i := 0 to High(CollapseCasesAscii) do
    EXPECT_EQ(CollapseCasesAscii[i].Output,
      CollapseWhitespaceASCII(SV(CollapseCasesAscii[i].Input), CollapseCasesAscii[i].Trim));
end;

{ the two functions differ only in the last kind }
procedure TestIsStringUTF8;
begin
  TestStructurallyValidUtf8(@IsStringUTF8);
  TestStructurallyInvalidUtf8(@IsStringUTF8);
  TestNoncharacters(@IsStringUTF8, False);
  TestStructurallyValidUtf8(@IsStringUTF8AllowingNoncharacters);
  TestStructurallyInvalidUtf8(@IsStringUTF8AllowingNoncharacters);
  TestNoncharacters(@IsStringUTF8AllowingNoncharacters, True);
end;

{ looks at several bytes at once, so each place must be tried }
procedure TestIsStringASCII;
var CharAscii: RawByteString; Char16Ascii: UnicodeString; Offset, Len, CharPos: LongInt;
begin
  CharAscii := '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF';
  UniqueString(CharAscii);
  { a string at every place in a word, of every length, with one character
    that is none of ASCII's }
  for Offset := 0 to 7 do
    for Len := 0 to Length(CharAscii) - Offset - 1 do
    begin
      EXPECT_TRUE(IsStringASCII(SV(CharAscii).Substr(Offset, Len)));
      for CharPos := Offset to Len - 1 do
      begin
        { makes one byte wrong, and then right again }
        CharAscii[CharPos + 1] := AnsiChar(Ord(CharAscii[CharPos + 1]) or $80);
        EXPECT_FALSE(IsStringASCII(SV(CharAscii).Substr(Offset, Len)));
        CharAscii[CharPos + 1] := AnsiChar(Ord(CharAscii[CharPos + 1]) and not $80);
      end;
    end;
  { the same with 16 bits }
  Char16Ascii := '01234567890ABCDEF01234567890ABCDEF';
  UniqueString(Char16Ascii);
  for Offset := 0 to 3 do
    for Len := 0 to Length(Char16Ascii) - Offset - 1 do
    begin
      EXPECT_TRUE(IsStringASCII(SV(Char16Ascii).Substr(Offset, Len)));
      for CharPos := Offset to Len - 1 do
      begin
        Char16Ascii[CharPos + 1] := WideChar(Ord(Char16Ascii[CharPos + 1]) or $80);
        EXPECT_FALSE(IsStringASCII(SV(Char16Ascii).Substr(Offset, Len)));
        { above 8 bits }
        Char16Ascii[CharPos + 1] := WideChar(Ord(Char16Ascii[CharPos + 1]) and not $80 or $100);
        EXPECT_FALSE(IsStringASCII(SV(Char16Ascii).Substr(Offset, Len)));
        Char16Ascii[CharPos + 1] := WideChar(Ord(Char16Ascii[CharPos + 1]) and not $100);
      end;
    end;
end;

{ to 16 bits and back }
procedure TestConvertASCII;
const
  CharCases: array[0..2] of RawByteString =
    ('Google Video', 'Hello, world'#10, '0123ABCDwxyz '#7#8#9#13#10'!+,.~');
  WideCases: array[0..2] of UnicodeString =
    ('Google Video', 'Hello, world'#10, '0123ABCDwxyz '#7#8#9#13#10'!+,.~');
var i: LongInt; StringWithNul, NarrowWithNul: RawByteString; String16WithNul: UnicodeString;
begin
  for i := 0 to High(CharCases) do
  begin
    EXPECT_TRUE(IsStringASCII(SV(CharCases[i])));
    EXPECT_EQ(WideCases[i], ASCIIToUTF16(CharCases[i]));
    EXPECT_EQ(CharCases[i], UTF16ToASCII(WideCases[i]));
  end;
  EXPECT_FALSE(IsStringASCII(SV('Google '#$80'Video')));
  EXPECT_EQ(SV(''), UTF16ToASCII(u('')));
  EXPECT_EQ(u(''), ASCIIToUTF16(SV('')));
  { a character 0 in the middle }
  StringWithNul := 'test'#0'string';
  String16WithNul := ASCIIToUTF16(StringWithNul);
  EXPECT_EQ(11, Length(String16WithNul));
  NarrowWithNul := UTF16ToASCII(String16WithNul);
  EXPECT_EQ(11, Length(NarrowWithNul));
  EXPECT_EQ(StringWithNul, NarrowWithNul);
end;

{ small letters }
procedure TestToLowerASCII;
begin
  EXPECT_EQ(Ord('c'), Ord(ToLowerASCII(AnsiChar('C'))));
  EXPECT_EQ(Ord('c'), Ord(ToLowerASCII(AnsiChar('c'))));
  EXPECT_EQ(Ord('2'), Ord(ToLowerASCII(AnsiChar('2'))));
  EXPECT_EQ(Ord('c'), Ord(ToLowerASCII(WideChar('C'))));
  EXPECT_EQ(Ord('c'), Ord(ToLowerASCII(WideChar('c'))));
  EXPECT_EQ(Ord('2'), Ord(ToLowerASCII(WideChar('2'))));
  EXPECT_EQ(SV('cc2'), ToLowerASCII(SV('Cc2')));
  EXPECT_EQ(u('cc2'), ToLowerASCII(u('Cc2')));
  { nothing but ASCII changes }
  EXPECT_EQ($C4, Ord(ToLowerASCII(AnsiChar($C4))));
  EXPECT_EQ($C4, Ord(ToLowerASCII(WideChar($C4))));
end;

{ capitals }
procedure TestToUpperASCII;
begin
  EXPECT_EQ(Ord('C'), Ord(ToUpperASCII(AnsiChar('C'))));
  EXPECT_EQ(Ord('C'), Ord(ToUpperASCII(AnsiChar('c'))));
  EXPECT_EQ(Ord('2'), Ord(ToUpperASCII(AnsiChar('2'))));
  EXPECT_EQ(Ord('C'), Ord(ToUpperASCII(WideChar('C'))));
  EXPECT_EQ(Ord('C'), Ord(ToUpperASCII(WideChar('c'))));
  EXPECT_EQ(Ord('2'), Ord(ToUpperASCII(WideChar('2'))));
  EXPECT_EQ(SV('CC2'), ToUpperASCII(SV('Cc2')));
  EXPECT_EQ(u('CC2'), ToUpperASCII(u('Cc2')));
  EXPECT_EQ($E4, Ord(ToUpperASCII(AnsiChar($E4))));
  EXPECT_EQ($E4, Ord(ToUpperASCII(WideChar($E4))));
end;

{ with 16 bits, and then with 8 }
procedure TestReplaceSubstringsAfterOffset;
var i: LongInt; Str: RawByteString; Str16: UnicodeString;
begin
  for i := 0 to High(ReplaceCases) do
    with ReplaceCases[i] do
    begin
      Str16 := ASCIIToUTF16(ReplaceCases[i].Str);
      ReplaceSubstringsAfterOffset(Str16, StartOffset, SV(ASCIIToUTF16(FindThis)), SV(ASCIIToUTF16(ReplaceWith)));
      EXPECT_EQ(ASCIIToUTF16(Expected), Str16);
    end;
  for i := 0 to High(ReplaceCases) do
  begin
    Str := ReplaceCases[i].Str;
    ReplaceSubstringsAfterOffset(Str, ReplaceCases[i].StartOffset, SV(ReplaceCases[i].FindThis), SV(ReplaceCases[i].ReplaceWith));
    EXPECT_EQ(ReplaceCases[i].Expected, Str);
  end;
end;

{ only one of them }
procedure TestReplaceFirstSubstringAfterOffset;
var i: LongInt; Str16: UnicodeString;
begin
  for i := 0 to High(ReplaceFirstCases) do
    with ReplaceFirstCases[i] do
    begin
      Str16 := ASCIIToUTF16(Str);
      ReplaceFirstSubstringAfterOffset(Str16, StartOffset, SV(ASCIIToUTF16(FindThis)), SV(ASCIIToUTF16(ReplaceWith)));
      EXPECT_EQ(ASCIIToUTF16(Expected), Str16);
    end;
end;

{ all digits, in capitals and small letters }
procedure TestHexDigitToInt;
begin
  EXPECT_EQ(0, HexDigitToInt(AnsiChar('0')));
  EXPECT_EQ(1, HexDigitToInt(AnsiChar('1')));
  EXPECT_EQ(2, HexDigitToInt(AnsiChar('2')));
  EXPECT_EQ(3, HexDigitToInt(AnsiChar('3')));
  EXPECT_EQ(4, HexDigitToInt(AnsiChar('4')));
  EXPECT_EQ(5, HexDigitToInt(AnsiChar('5')));
  EXPECT_EQ(6, HexDigitToInt(AnsiChar('6')));
  EXPECT_EQ(7, HexDigitToInt(AnsiChar('7')));
  EXPECT_EQ(8, HexDigitToInt(AnsiChar('8')));
  EXPECT_EQ(9, HexDigitToInt(AnsiChar('9')));
  EXPECT_EQ(10, HexDigitToInt(AnsiChar('A')));
  EXPECT_EQ(11, HexDigitToInt(AnsiChar('B')));
  EXPECT_EQ(12, HexDigitToInt(AnsiChar('C')));
  EXPECT_EQ(13, HexDigitToInt(AnsiChar('D')));
  EXPECT_EQ(14, HexDigitToInt(AnsiChar('E')));
  EXPECT_EQ(15, HexDigitToInt(AnsiChar('F')));
  EXPECT_EQ(10, HexDigitToInt(AnsiChar('a')));
  EXPECT_EQ(11, HexDigitToInt(AnsiChar('b')));
  EXPECT_EQ(12, HexDigitToInt(AnsiChar('c')));
  EXPECT_EQ(13, HexDigitToInt(AnsiChar('d')));
  EXPECT_EQ(14, HexDigitToInt(AnsiChar('e')));
  EXPECT_EQ(15, HexDigitToInt(AnsiChar('f')));
end;

{ with something between the parts, also if they are empty }
procedure TestJoinString;
var Parts: TStringArray;
begin
  Parts := nil;
  EXPECT_EQ(SV(''), JoinString(Parts, SV(', ')));
  Parts := [''];
  EXPECT_EQ(SV(''), JoinString(Parts, SV(', ')));
  Parts := ['a'];
  EXPECT_EQ(SV('a'), JoinString(Parts, SV(', ')));
  Parts := ['a', 'b', 'c'];
  EXPECT_EQ(SV('a, b, c'), JoinString(Parts, SV(', ')));
  Parts := ['a', 'b', 'c', ''];
  EXPECT_EQ(SV('a, b, c, '), JoinString(Parts, SV(', ')));
  Parts := ['a', 'b', 'c', '', ' '];
  EXPECT_EQ(SV('a|b|c|| '), JoinString(Parts, SV('|')));
end;

{ the same with 16 bits }
procedure TestJoinString16;
var Parts: TStringArray16;
begin
  Parts := nil;
  EXPECT_EQ(u(''), JoinString(Parts, u(', ')));
  Parts := [''];
  EXPECT_EQ(u(''), JoinString(Parts, u(', ')));
  Parts := ['a'];
  EXPECT_EQ(u('a'), JoinString(Parts, u(', ')));
  Parts := ['a', 'b', 'c'];
  EXPECT_EQ(u('a, b, c'), JoinString(Parts, u(', ')));
  Parts := ['a', 'b', 'c', ''];
  EXPECT_EQ(u('a, b, c, '), JoinString(Parts, u(', ')));
  Parts := ['a', 'b', 'c', '', ' '];
  EXPECT_EQ(u('a|b|c|| '), JoinString(Parts, u('|')));
end;

{ from parts that point into other texts }
procedure TestJoinStringPiece;
var Empty: TStringView;
begin
  Empty := SV('');
  EXPECT_EQ(SV(''), JoinString([Empty], SV(', ')));
  EXPECT_EQ(SV('a'), JoinString([SV('a')], SV(', ')));
  EXPECT_EQ(SV('a, b, c'), JoinString([SV('a'), SV('b'), SV('c')], SV(', ')));
  EXPECT_EQ(SV('a, b, c, '), JoinString([SV('a'), SV('b'), SV('c'), Empty], SV(', ')));
  EXPECT_EQ(SV('a|b|c|| '), JoinString([SV('a'), SV('b'), SV('c'), Empty, SV(' ')], SV('|')));
end;

procedure TestJoinStringPiece16;
begin
  EXPECT_EQ(u(''), JoinString([u('')], u(', ')));
  EXPECT_EQ(u('a'), JoinString([u('a')], u(', ')));
  EXPECT_EQ(u('a, b, c'), JoinString([u('a'), u('b'), u('c')], u(', ')));
  EXPECT_EQ(u('a, b, c, '), JoinString([u('a'), u('b'), u('c'), u('')], u(', ')));
  EXPECT_EQ(u('a|b|c|| '), JoinString([u('a'), u('b'), u('c'), u(''), u(' ')], u('|')));
end;

{ whether capitals count or not; every text begins with nothing }
procedure TestStartsWith;
begin
  EXPECT_TRUE(StartsWith(SV('javascript:url'), SV('javascript'), SENSITIVE));
  EXPECT_FALSE(StartsWith(SV('JavaScript:url'), SV('javascript'), SENSITIVE));
  EXPECT_TRUE(StartsWith(SV('javascript:url'), SV('javascript'), INSENSITIVE_ASCII));
  EXPECT_TRUE(StartsWith(SV('JavaScript:url'), SV('javascript'), INSENSITIVE_ASCII));
  EXPECT_FALSE(StartsWith(SV('java'), SV('javascript'), SENSITIVE));
  EXPECT_FALSE(StartsWith(SV('java'), SV('javascript'), INSENSITIVE_ASCII));
  EXPECT_FALSE(StartsWith(SV(''), SV('javascript'), INSENSITIVE_ASCII));
  EXPECT_FALSE(StartsWith(SV(''), SV('javascript'), SENSITIVE));
  EXPECT_TRUE(StartsWith(SV('java'), SV(''), INSENSITIVE_ASCII));
  EXPECT_TRUE(StartsWith(SV('java'), SV(''), SENSITIVE));
  EXPECT_TRUE(StartsWith(u('javascript:url'), u('javascript'), SENSITIVE));
  EXPECT_FALSE(StartsWith(u('JavaScript:url'), u('javascript'), SENSITIVE));
  EXPECT_TRUE(StartsWith(u('javascript:url'), u('javascript'), INSENSITIVE_ASCII));
  EXPECT_TRUE(StartsWith(u('JavaScript:url'), u('javascript'), INSENSITIVE_ASCII));
  EXPECT_FALSE(StartsWith(u('java'), u('javascript'), SENSITIVE));
  EXPECT_FALSE(StartsWith(u('java'), u('javascript'), INSENSITIVE_ASCII));
  EXPECT_FALSE(StartsWith(u(''), u('javascript'), INSENSITIVE_ASCII));
  EXPECT_FALSE(StartsWith(u(''), u('javascript'), SENSITIVE));
  EXPECT_TRUE(StartsWith(u('java'), u(''), INSENSITIVE_ASCII));
  EXPECT_TRUE(StartsWith(u('java'), u(''), SENSITIVE));
end;

{ the same for the end }
procedure TestEndsWith;
begin
  EXPECT_TRUE(EndsWith(u('Foo.plugin'), u('.plugin'), SENSITIVE));
  EXPECT_FALSE(EndsWith(u('Foo.Plugin'), u('.plugin'), SENSITIVE));
  EXPECT_TRUE(EndsWith(u('Foo.plugin'), u('.plugin'), INSENSITIVE_ASCII));
  EXPECT_TRUE(EndsWith(u('Foo.Plugin'), u('.plugin'), INSENSITIVE_ASCII));
  EXPECT_FALSE(EndsWith(u('.plug'), u('.plugin'), SENSITIVE));
  EXPECT_FALSE(EndsWith(u('.plug'), u('.plugin'), INSENSITIVE_ASCII));
  EXPECT_FALSE(EndsWith(u('Foo.plugin Bar'), u('.plugin'), SENSITIVE));
  EXPECT_FALSE(EndsWith(u('Foo.plugin Bar'), u('.plugin'), INSENSITIVE_ASCII));
  EXPECT_FALSE(EndsWith(u(''), u('.plugin'), INSENSITIVE_ASCII));
  EXPECT_FALSE(EndsWith(u(''), u('.plugin'), SENSITIVE));
  EXPECT_TRUE(EndsWith(u('Foo.plugin'), u(''), INSENSITIVE_ASCII));
  EXPECT_TRUE(EndsWith(u('Foo.plugin'), u(''), SENSITIVE));
  EXPECT_TRUE(EndsWith(u('.plugin'), u('.plugin'), INSENSITIVE_ASCII));
  EXPECT_TRUE(EndsWith(u('.plugin'), u('.plugin'), SENSITIVE));
  EXPECT_TRUE(EndsWith(u(''), u(''), INSENSITIVE_ASCII));
  EXPECT_TRUE(EndsWith(u(''), u(''), SENSITIVE));
end;

{ what is left without the beginning, or no value if it begins otherwise }
procedure TestRemovePrefix;
var result: TStringView; result16: TStringView16;
begin
  result := RemovePrefix(SV(''), SV(''));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  result := RemovePrefix(SV(''), SV(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  EXPECT_FALSE(RemovePrefix(SV(''), SV('xyz')).HasValue);
  EXPECT_FALSE(RemovePrefix(SV(''), SV('xyZ'), INSENSITIVE_ASCII).HasValue);
  result := RemovePrefix(SV('xyz'), SV(''));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('xyz'), result);
  result := RemovePrefix(SV('Xyz'), SV(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('Xyz'), result);
  EXPECT_FALSE(RemovePrefix(SV('abc'), SV('xyz')).HasValue);
  EXPECT_FALSE(RemovePrefix(SV('abc'), SV('xyz'), INSENSITIVE_ASCII).HasValue);
  result := RemovePrefix(SV('xyz'), SV('xyz'));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  result := RemovePrefix(SV('Xyz'), SV('xyZ'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  EXPECT_EQ(SV(''), result);
  EXPECT_FALSE(RemovePrefix(SV('Xyz'), SV('xyZ')).HasValue);
  result := RemovePrefix(SV('xyz123'), SV('xyz'));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('123'), result);
  result := RemovePrefix(SV('Xyz123'), SV('xyz'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('123'), result);
  { the same with 16 bits }
  result16 := RemovePrefix(u(''), u(''));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  result16 := RemovePrefix(u(''), u(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  EXPECT_FALSE(RemovePrefix(u(''), u('xyz')).HasValue);
  EXPECT_FALSE(RemovePrefix(u(''), u('xyZ'), INSENSITIVE_ASCII).HasValue);
  result16 := RemovePrefix(u('xyz'), u(''));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('xyz'), result16);
  result16 := RemovePrefix(u('Xyz'), u(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('Xyz'), result16);
  EXPECT_FALSE(RemovePrefix(u('abc'), u('xyz')).HasValue);
  EXPECT_FALSE(RemovePrefix(u('abc'), u('xyz'), INSENSITIVE_ASCII).HasValue);
  result16 := RemovePrefix(u('xyz'), u('xyz'));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  result16 := RemovePrefix(u('Xyz'), u('xyZ'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  EXPECT_EQ(u(''), result16);
  EXPECT_FALSE(RemovePrefix(u('Xyz'), u('xyZ')).HasValue);
  result16 := RemovePrefix(u('xyz123'), u('xyz'));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('123'), result16);
  result16 := RemovePrefix(u('Xyz123'), u('xyz'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('123'), result16);
end;

{ what is left without the end }
procedure TestRemoveSuffix;
var result: TStringView; result16: TStringView16;
begin
  result := RemoveSuffix(SV(''), SV(''));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  result := RemoveSuffix(SV(''), SV(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  EXPECT_FALSE(RemoveSuffix(SV(''), SV('xyz')).HasValue);
  EXPECT_FALSE(RemoveSuffix(SV(''), SV('xyZ'), INSENSITIVE_ASCII).HasValue);
  result := RemoveSuffix(SV('xyz'), SV(''));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('xyz'), result);
  result := RemoveSuffix(SV('Xyz'), SV(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('Xyz'), result);
  EXPECT_FALSE(RemoveSuffix(SV('abc'), SV('xyz')).HasValue);
  EXPECT_FALSE(RemoveSuffix(SV('abc'), SV('xyz'), INSENSITIVE_ASCII).HasValue);
  result := RemoveSuffix(SV('xyz'), SV('xyz'));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  result := RemoveSuffix(SV('Xyz'), SV('xyZ'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV(''), result);
  EXPECT_EQ(SV(''), result);
  EXPECT_FALSE(RemoveSuffix(SV('Xyz'), SV('xyZ')).HasValue);
  result := RemoveSuffix(SV('123xyz'), SV('xyz'));
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('123'), result);
  result := RemoveSuffix(SV('123Xyz'), SV('xyZ'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result.HasValue);
  EXPECT_EQ(SV('123'), result);
  { the same with 16 bits }
  result16 := RemoveSuffix(u(''), u(''));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  result16 := RemoveSuffix(u(''), u(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  EXPECT_FALSE(RemoveSuffix(u(''), u('xyz')).HasValue);
  EXPECT_FALSE(RemoveSuffix(u(''), u('xyZ'), INSENSITIVE_ASCII).HasValue);
  result16 := RemoveSuffix(u('xyz'), u(''));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('xyz'), result16);
  result16 := RemoveSuffix(u('Xyz'), u(''), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('Xyz'), result16);
  EXPECT_FALSE(RemoveSuffix(u('abc'), u('xyz')).HasValue);
  EXPECT_FALSE(RemoveSuffix(u('abc'), u('xyz'), INSENSITIVE_ASCII).HasValue);
  result16 := RemoveSuffix(u('xyz'), u('xyz'));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  result16 := RemoveSuffix(u('Xyz'), u('xyZ'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u(''), result16);
  EXPECT_EQ(u(''), result16);
  EXPECT_FALSE(RemoveSuffix(u('Xyz'), u('xyZ')).HasValue);
  result16 := RemoveSuffix(u('123xyz'), u('xyz'));
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('123'), result16);
  result16 := RemoveSuffix(u('123Xyz'), u('xyZ'), INSENSITIVE_ASCII);
  EXPECT_TRUE(result16.HasValue);
  EXPECT_EQ(u('123'), result16);
end;

{ where the texts were put in, in the order of their numbers }
procedure TestGetStringFWithOffsets;
var Offsets: TSizeArray;
begin
  Offsets := nil;
  ReplaceStringPlaceholders(u('Hello, $1. Your number is $2.'), ['1', '2'], @Offsets);
  EXPECT_EQ(2, Length(Offsets));
  EXPECT_EQ(7, Offsets[0]);
  EXPECT_EQ(25, Offsets[1]);
  Offsets := nil;
  ReplaceStringPlaceholders(u('Hello, $2. Your number is $1.'), ['1', '2'], @Offsets);
  EXPECT_EQ(2, Length(Offsets));
  EXPECT_EQ(25, Offsets[0]);
  EXPECT_EQ(7, Offsets[1]);
end;

procedure TestReplaceStringPlaceholdersTooFew;
begin
  { more numbers than texts: the others become nothing }
  EXPECT_EQ(u('9aa,8bb,7cc,d,e,f,9ag,8bh,7ci'),
    ReplaceStringPlaceholders(u('$1a,$2b,$3c,$4d,$5e,$6f,$1g,$2h,$3i'), ['9a', '8b', '7c']));
end;

procedure TestReplaceStringPlaceholders;
begin
  EXPECT_EQ(u('9aa,8bb,7cc,6dd,5ee,4ff,3gg,2hh,1ii'),
    ReplaceStringPlaceholders(u('$1a,$2b,$3c,$4d,$5e,$6f,$7g,$8h,$9i'),
    ['9a', '8b', '7c', '6d', '5e', '4f', '3g', '2h', '1i']));
end;

{ some texts are longer than what they replace, and some shorter }
procedure TestReplaceStringPlaceholdersNetExpansionWithContraction;
const
  ExpectedOffsets: array[0..8] of LongInt = (0, 8, 11, 18, 21, 29, 32, 39, 42);
var Subst: TStringArray16; Offsets: TSizeArray; Expected: UnicodeString; i: LongInt;
begin
  Subst := ['9a____', 'B', '7c___', 'd', '5e____', 'F', '3g___', 'h', '1i_____'];
  Expected := '9a____a,Bb,7c___c,dd,5e____e,Ff,3g___g,hh,1i_____i';
  EXPECT_EQ(Expected, ReplaceStringPlaceholders(u('$1a,$2b,$3c,$4d,$5e,$6f,$7g,$8h,$9i'), Subst));
  Offsets := nil;
  EXPECT_EQ(Expected, ReplaceStringPlaceholders(u('$1a,$2b,$3c,$4d,$5e,$6f,$7g,$8h,$9i'), Subst, @Offsets));
  EXPECT_EQ(Length(Subst), Length(Offsets));
  for i := 0 to High(Offsets) do
  begin
    EXPECT_EQ(ExpectedOffsets[i], Offsets[i]);
    { that text stands there }
    EXPECT_EQ(SV(Expected).Substr(ExpectedOffsets[i], Length(Subst[i])), Subst[i]);
  end;
end;

{ in another order }
procedure TestReplaceStringPlaceholdersNetContractionWithExpansion;
begin
  EXPECT_EQ(u('XYZW_xyzw'), ReplaceStringPlaceholders(u('$3_$4$2$1$5'), ['z', 'y', 'XYZW', 'x', 'w']));
end;

{ only one digit counts, so this is 1 and then a 6 }
procedure TestReplaceStringPlaceholdersOneDigit;
begin
  EXPECT_EQ(u(' 1a6 '), ReplaceStringPlaceholders(u(' $16 '), ['1a']));
end;

{ anything else behind the dollar vanishes with it }
procedure TestReplaceStringPlaceholdersInvalidPlaceholder;
begin
  EXPECT_EQ(u('+++1a+'), ReplaceStringPlaceholders(u('+$-+$A+$1+'), ['1a']));
end;

procedure TestReplaceStringPlaceholdersArray;
begin
  EXPECT_EQ(u('hello, world!'), ReplaceStringPlaceholders(u('$2, $1!'), ['world', 'hello']));
end;

{ nothing to replace }
procedure TestReplaceStringPlaceholdersNoPlaceholder;
begin
  EXPECT_EQ(u('no dollar'), ReplaceStringPlaceholders(u('no dollar'), ['unused']));
end;

{ where the only one was put in }
procedure TestReplaceStringPlaceholdersSingleOffset;
var Offsets: TSizeArray;
begin
  Offsets := nil;
  EXPECT_EQ(u('a car'), ReplaceStringPlaceholders(u('a $1'), ['car'], @Offsets));
  EXPECT_EQ(1, Length(Offsets));
  EXPECT_EQ(2, Offsets[0]);
end;

procedure TestReplaceStringPlaceholdersInitializerList;
begin
  EXPECT_EQ(u('to be or not to be that is the question'),
    ReplaceStringPlaceholders(u('to $1 or $2 to $3 that $4 the $5'), ['be', 'not', 'be', 'is', 'question']));
end;

procedure TestStdStringReplaceStringPlaceholders;
begin
  EXPECT_EQ(SV('9aa,8bb,7cc,6dd,5ee,4ff,3gg,2hh,1ii'),
    ReplaceStringPlaceholders(SV('$1a,$2b,$3c,$4d,$5e,$6f,$7g,$8h,$9i'),
    ['9a', '8b', '7c', '6d', '5e', '4f', '3g', '2h', '1i']));
end;

{ the same one twice, and some that are not used }
procedure TestStdStringReplaceStringPlaceholdersMultipleMatches;
var Offsets: TSizeArray;
begin
  EXPECT_EQ(SV('4 * 4 == 16'), ReplaceStringPlaceholders(SV('$1 * $1 == $4'), ['4', '?', '!', '16']));
  Offsets := nil;
  EXPECT_EQ(SV('4 * 4 == 16'), ReplaceStringPlaceholders(SV('$1 * $1 == $4'), ['4', '?', '!', '16'], @Offsets));
  EXPECT_EQ(3, Length(Offsets));
  EXPECT_EQ(0, Offsets[0]);
  EXPECT_EQ(4, Offsets[1]);
  EXPECT_EQ(9, Offsets[2]);
end;

procedure TestStdStringReplaceStringPlaceholdersArray;
begin
  EXPECT_EQ(SV('hello, world!'), ReplaceStringPlaceholders(SV('$2, $1!'), ['world', 'hello']));
end;

procedure TestStdStringReplaceStringPlaceholdersInitializerList;
begin
  EXPECT_EQ(SV('to be or not to be that is the question'),
    ReplaceStringPlaceholders(SV('to $1 or $2 to $3 that $4 the $5'), ['be', 'not', 'be', 'is', 'question']));
end;

{ several dollars are one less, and no place for a text }
procedure TestReplaceStringPlaceholdersConsecutiveDollarSigns;
begin
  EXPECT_EQ(SV('$1 $$2 $$$3'), ReplaceStringPlaceholders(SV('$$1 $$$2 $$$$3'), ['a', 'b', 'c']));
end;

{ into the string that it reads }
procedure TestRemoveChars;
var Input: RawByteString;
begin
  Input := 'A-+bc/d!*';
  EXPECT_TRUE(RemoveChars(SV(Input), SV('-/+*'), Input));
  EXPECT_EQ(SV('Abcd!'), Input);
  { the second time there is nothing left to remove }
  EXPECT_FALSE(RemoveChars(SV(Input), SV('-/+*'), Input));
  EXPECT_EQ(SV('Abcd!'), Input);
  Input := '';
  EXPECT_FALSE(RemoveChars(SV(Input), SV('-/+*'), Input));
  EXPECT_EQ(SV(''), Input);
end;

{ each of these characters becomes a text }
procedure TestReplaceChars;
var i: LongInt; Output: RawByteString;
begin
  for i := 0 to High(ReplaceCharsCases) do
  begin
    Output := '';
    EXPECT_EQ(Ord(ReplaceCharsCases[i].Result_), Ord(ReplaceChars(SV(ReplaceCharsCases[i].Input),
      SV(ReplaceCharsCases[i].ReplaceChars), SV(ReplaceCharsCases[i].ReplaceWith), Output)), ReplaceCharsCases[i].Input);
    EXPECT_EQ(ReplaceCharsCases[i].Output, Output);
    { into the string that it reads }
    Output := ReplaceCharsCases[i].Input;
    EXPECT_EQ(Ord(ReplaceCharsCases[i].Result_), Ord(ReplaceChars(SV(Output),
      SV(ReplaceCharsCases[i].ReplaceChars), SV(ReplaceCharsCases[i].ReplaceWith), Output)), ReplaceCharsCases[i].Input);
    EXPECT_EQ(ReplaceCharsCases[i].Output, Output);
  end;
end;

{ whether there is nothing else in it }
procedure TestContainsOnlyChars;
begin
  EXPECT_TRUE(ContainsOnlyChars(SV(''), SV('')));
  EXPECT_FALSE(ContainsOnlyChars(SV('Hello'), SV('')));
  EXPECT_TRUE(ContainsOnlyChars(SV(''), SV('1234')));
  EXPECT_TRUE(ContainsOnlyChars(SV('1'), SV('1234')));
  EXPECT_TRUE(ContainsOnlyChars(SV('1'), SV('4321')));
  EXPECT_TRUE(ContainsOnlyChars(SV('123'), SV('4321')));
  EXPECT_FALSE(ContainsOnlyChars(SV('123a'), SV('4321')));
  EXPECT_TRUE(ContainsOnlyChars(SV(''), SV(kWhitespaceASCII)));
  EXPECT_TRUE(ContainsOnlyChars(SV(' '), SV(kWhitespaceASCII)));
  EXPECT_TRUE(ContainsOnlyChars(SV(#9), SV(kWhitespaceASCII)));
  EXPECT_TRUE(ContainsOnlyChars(SV(#9' '#13' '#10'  '), SV(kWhitespaceASCII)));
  EXPECT_FALSE(ContainsOnlyChars(SV('a'), SV(kWhitespaceASCII)));
  EXPECT_FALSE(ContainsOnlyChars(SV(#9'hello'#13' '#10'  '), SV(kWhitespaceASCII)));
  EXPECT_TRUE(ContainsOnlyChars(u(''), SV(kWhitespaceUTF16)));
  EXPECT_TRUE(ContainsOnlyChars(u(' '), SV(kWhitespaceUTF16)));
  EXPECT_TRUE(ContainsOnlyChars(u(#9), SV(kWhitespaceUTF16)));
  EXPECT_TRUE(ContainsOnlyChars(u(#9' '#13' '#10'  '), SV(kWhitespaceUTF16)));
  EXPECT_FALSE(ContainsOnlyChars(u('a'), SV(kWhitespaceUTF16)));
  EXPECT_FALSE(ContainsOnlyChars(u(#9'hello'#13' '#10'  '), SV(kWhitespaceUTF16)));
end;

{ capitals are the same as small letters, but only in ASCII }
procedure TestCompareCaseInsensitiveASCII;
begin
  EXPECT_EQ(0, CompareCaseInsensitiveASCII(SV(''), SV('')));
  EXPECT_EQ(0, CompareCaseInsensitiveASCII(SV('Asdf'), SV('aSDf')));
  EXPECT_EQ(-1, CompareCaseInsensitiveASCII(SV('Asdf'), SV('aSDfA')));
  EXPECT_EQ(1, CompareCaseInsensitiveASCII(SV('AsdfA'), SV('aSDf')));
  EXPECT_EQ(-1, CompareCaseInsensitiveASCII(SV('AsdfA'), SV('aSDfb')));
  EXPECT_EQ(1, CompareCaseInsensitiveASCII(SV('Asdfb'), SV('aSDfA')));
  { the same letter beyond ASCII }
  EXPECT_EQ(0, CompareCaseInsensitiveASCII(SV('aaa '#$C3#$A4), SV('AAA '#$C3#$A4)));
  { a capital beyond ASCII is another letter }
  EXPECT_EQ(-1, CompareCaseInsensitiveASCII(SV('AAA '#$C3#$84), SV('aaa '#$C3#$A4)));
  EXPECT_EQ(1, CompareCaseInsensitiveASCII(SV('aaa '#$C3#$A4), SV('AAA '#$C3#$84)));
  EXPECT_EQ(-1, CompareCaseInsensitiveASCII(SV('a'), SV(#$C3#$A4)));
  EXPECT_EQ(1, CompareCaseInsensitiveASCII(SV(#$C3#$A4), SV('a')));
end;

{ also between texts of 8 and 16 bits }
procedure TestEqualsCaseInsensitiveASCII;
begin
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(SV(''), SV('')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(SV('Asdf'), SV('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(SV('bsdf'), SV('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(SV('Asdf'), SV('aSDFz')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(u(''), u('')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(u('Asdf'), u('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(u('bsdf'), u('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(u('Asdf'), u('aSDFz')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(u(''), SV('')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(u('Asdf'), SV('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(u('bsdf'), SV('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(u('Asdf'), SV('aSDFz')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(SV(''), u('')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(SV('Asdf'), u('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(SV('bsdf'), u('aSDF')));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(SV('Asdf'), u('aSDFz')));
  EXPECT_TRUE(EqualsCaseInsensitiveASCII(SV('aaa '#$C3#$A4), SV('AAA '#$C3#$A4)));
  EXPECT_FALSE(EqualsCaseInsensitiveASCII(SV('aaa '#$C3#$84), SV('AAA '#$C3#$A4)));
end;

{ what counts as a blank in Unicode }
procedure TestIsUnicodeWhitespace;
begin
  EXPECT_FALSE(IsUnicodeWhitespace(WideChar(#0)));
  EXPECT_FALSE(IsUnicodeWhitespace(WideChar('A')));
  EXPECT_FALSE(IsUnicodeWhitespace(WideChar('0')));
  EXPECT_FALSE(IsUnicodeWhitespace(WideChar('.')));
  EXPECT_FALSE(IsUnicodeWhitespace(WideChar(';')));
  EXPECT_FALSE(IsUnicodeWhitespace(WideChar(#$4100)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(' ')));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#$00A0)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#$3000)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#9)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#13)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#11)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#12)));
  EXPECT_TRUE(IsUnicodeWhitespace(WideChar(#10)));
end;

procedure RegisterTests;
begin
  TEST('StringUtilTest', 'TruncateUTF8ToByteSize', @TestTruncateUTF8ToByteSize);
  TEST('StringUtilTest', 'TrimWhitespace', @TestTrimWhitespace);
  TEST('StringUtilTest', 'CollapseWhitespace', @TestCollapseWhitespace);
  TEST('StringUtilTest', 'CollapseWhitespaceASCII', @TestCollapseWhitespaceASCII);
  TEST('StringUtilTest', 'IsStringUTF8', @TestIsStringUTF8);
  TEST('StringUtilTest', 'IsStringASCII', @TestIsStringASCII);
  TEST('StringUtilTest', 'ConvertASCII', @TestConvertASCII);
  TEST('StringUtilTest', 'ToLowerASCII', @TestToLowerASCII);
  TEST('StringUtilTest', 'ToUpperASCII', @TestToUpperASCII);
  TEST('StringUtilTest', 'ReplaceSubstringsAfterOffset', @TestReplaceSubstringsAfterOffset);
  TEST('StringUtilTest', 'ReplaceFirstSubstringAfterOffset', @TestReplaceFirstSubstringAfterOffset);
  TEST('StringUtilTest', 'HexDigitToInt', @TestHexDigitToInt);
  TEST('StringUtilTest', 'JoinString', @TestJoinString);
  TEST('StringUtilTest', 'JoinString16', @TestJoinString16);
  TEST('StringUtilTest', 'JoinStringPiece', @TestJoinStringPiece);
  TEST('StringUtilTest', 'JoinStringPiece16', @TestJoinStringPiece16);
  TEST('StringUtilTest', 'StartsWith', @TestStartsWith);
  TEST('StringUtilTest', 'EndsWith', @TestEndsWith);
  TEST('StringUtilTest', 'RemovePrefix', @TestRemovePrefix);
  TEST('StringUtilTest', 'RemoveSuffix', @TestRemoveSuffix);
  TEST('StringUtilTest', 'GetStringFWithOffsets', @TestGetStringFWithOffsets);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersTooFew', @TestReplaceStringPlaceholdersTooFew);
  TEST('StringUtilTest', 'ReplaceStringPlaceholders', @TestReplaceStringPlaceholders);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersNetExpansionWithContraction', @TestReplaceStringPlaceholdersNetExpansionWithContraction);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersNetContractionWithExpansion', @TestReplaceStringPlaceholdersNetContractionWithExpansion);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersOneDigit', @TestReplaceStringPlaceholdersOneDigit);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersInvalidPlaceholder', @TestReplaceStringPlaceholdersInvalidPlaceholder);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersArray', @TestReplaceStringPlaceholdersArray);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersNoPlaceholder', @TestReplaceStringPlaceholdersNoPlaceholder);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersSingleOffset', @TestReplaceStringPlaceholdersSingleOffset);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersInitializerList', @TestReplaceStringPlaceholdersInitializerList);
  TEST('StringUtilTest', 'StdStringReplaceStringPlaceholders', @TestStdStringReplaceStringPlaceholders);
  TEST('StringUtilTest', 'StdStringReplaceStringPlaceholdersMultipleMatches', @TestStdStringReplaceStringPlaceholdersMultipleMatches);
  TEST('StringUtilTest', 'StdStringReplaceStringPlaceholdersArray', @TestStdStringReplaceStringPlaceholdersArray);
  TEST('StringUtilTest', 'StdStringReplaceStringPlaceholdersInitializerList', @TestStdStringReplaceStringPlaceholdersInitializerList);
  TEST('StringUtilTest', 'ReplaceStringPlaceholdersConsecutiveDollarSigns', @TestReplaceStringPlaceholdersConsecutiveDollarSigns);
  TEST('StringUtilTest', 'RemoveChars', @TestRemoveChars);
  TEST('StringUtilTest', 'ReplaceChars', @TestReplaceChars);
  TEST('StringUtilTest', 'ContainsOnlyChars', @TestContainsOnlyChars);
  TEST('StringUtilTest', 'CompareCaseInsensitiveASCII', @TestCompareCaseInsensitiveASCII);
  TEST('StringUtilTest', 'EqualsCaseInsensitiveASCII', @TestEqualsCaseInsensitiveASCII);
  TEST('StringUtilTest', 'IsUnicodeWhitespace', @TestIsUnicodeWhitespace);
end;

end.
