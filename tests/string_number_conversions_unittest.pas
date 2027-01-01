{ string_number_conversions_unittest - ported from
  base/strings/string_number_conversions_unittest.cc, Chromium
  150.0.7871.323. The names are the original's. Copyright 2012 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  RoundTrip is not in the original: it is here because the conversion of
  doubles is not the original's either. }
unit string_number_conversions_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses Math, base.bit_cast, base.strings.string_view, base.strings.string_number_conversions, base.strings.utf_string_conversions,
  blaise.testing;

{ the text, the number that should come out, and whether the text was right }
type
  TIntCase = record
    Input: RawByteString;
    Output: LongInt;
    Success: Boolean;
  end;
  TUintCase = record
    Input: RawByteString;
    Output: LongWord;
    Success: Boolean;
  end;
  TInt64Case = record
    Input: RawByteString;
    Output: Int64;
    Success: Boolean;
  end;
  TUint64Case = record
    Input: RawByteString;
    Output: QWord;
    Success: Boolean;
  end;
  TDoubleCase = record
    Input: RawByteString;
    Output: Double;
    Success: Boolean;
  end;
  { the number is compared bit by bit }
  TStrtodCase = record
    Input: RawByteString;
    Output: QWord;
  end;
  TToStringCase = record
    Num: Int64;
    Signed, Unsigned: RawByteString;
  end;
  TUint64ToString = record
    Input: QWord;
    Output: RawByteString;
  end;
  TBytesCase = record
    Input, Output: RawByteString;
    OutputLen: LongInt;
    Success: Boolean;
  end;
  TDoubleToString = record
    Input: Double;
    Expected: RawByteString;
  end;
  TFixedCase = record
    Input: Double;
    Digits: LongInt;
    Expected: RawByteString;
  end;

{ what fails gives still a number: what was read so far, or the end of the
  range }
const
  SizeTMaxString = {$ifdef CPU64}'18446744073709551615'{$else}'4294967295'{$endif};

  { as text, with a sign and without }
  IntTests: array[0..3] of TToStringCase = (
    (Num: 0; Signed: '0'; Unsigned: '0'),
    (Num: -1; Signed: '-1'; Unsigned: '4294967295'),
    (Num: High(LongInt); Signed: '2147483647'; Unsigned: '2147483647'),
    (Num: Low(LongInt); Signed: '-2147483648'; Unsigned: '2147483648'));

  Int64Tests: array[0..3] of TToStringCase = (
    (Num: 0; Signed: '0'; Unsigned: '0'),
    (Num: -1; Signed: '-1'; Unsigned: '18446744073709551615'),
    (Num: High(Int64); Signed: '9223372036854775807'; Unsigned: '9223372036854775807'),
    (Num: Low(Int64); Signed: '-9223372036854775808'; Unsigned: '9223372036854775808'));

  Uint64ToStringCases: array[0..3] of TUint64ToString = (
    (Input: 0; Output: '0'),
    (Input: 42; Output: '42'),
    (Input: High(LongInt); Output: '2147483647'),
    (Input: High(QWord); Output: '18446744073709551615'));

  SizeTToStringCases: array[0..6] of TUint64ToString = (
    (Input: 0; Output: '0'),
    (Input: 9; Output: '9'),
    (Input: 42; Output: '42'),
    (Input: High(LongInt); Output: '2147483647'),
    (Input: 2147483648; Output: '2147483648'),
    (Input: 99999999999; Output: '99999999999'),
    (Input: High(SizeUInt); Output: SizeTMaxString));

  { spaces, letters and points are wrong, and so is what is too large }
  StringToIntCases: array[0..23] of TIntCase = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 42; Success: true),
    (Input: '42'#$99; Output: 42; Success: false),
    (Input: #$99'42'#$99; Output: 0; Success: false),
    (Input: '-2147483648'; Output: Low(LongInt); Success: true),
    (Input: '2147483647'; Output: High(LongInt); Success: true),
    (Input: ''; Output: 0; Success: false),
    (Input: ' 42'; Output: 42; Success: false),
    (Input: '42 '; Output: 42; Success: false),
    (Input: #9#10#11#12#13' 42'; Output: 42; Success: false),
    (Input: 'blah42'; Output: 0; Success: false),
    (Input: '42blah'; Output: 42; Success: false),
    (Input: 'blah42blah'; Output: 0; Success: false),
    (Input: '-273.15'; Output: -273; Success: false),
    (Input: '+98.6'; Output: 98; Success: false),
    (Input: '--123'; Output: 0; Success: false),
    (Input: '++123'; Output: 0; Success: false),
    (Input: '-+123'; Output: 0; Success: false),
    (Input: '+-123'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: '-2147483649'; Output: Low(LongInt); Success: false),
    (Input: '-99999999999'; Output: Low(LongInt); Success: false),
    (Input: '2147483648'; Output: High(LongInt); Success: false),
    (Input: '99999999999'; Output: High(LongInt); Success: false));

  { below 0 there is nothing }
  StringToUintCases: array[0..24] of TUintCase = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 42; Success: true),
    (Input: '42'#$99; Output: 42; Success: false),
    (Input: #$99'42'#$99; Output: 0; Success: false),
    (Input: '-2147483648'; Output: 0; Success: false),
    (Input: '2147483647'; Output: High(LongInt); Success: true),
    (Input: ''; Output: 0; Success: false),
    (Input: ' 42'; Output: 42; Success: false),
    (Input: '42 '; Output: 42; Success: false),
    (Input: #9#10#11#12#13' 42'; Output: 42; Success: false),
    (Input: 'blah42'; Output: 0; Success: false),
    (Input: '42blah'; Output: 42; Success: false),
    (Input: 'blah42blah'; Output: 0; Success: false),
    (Input: '-273.15'; Output: 0; Success: false),
    (Input: '+98.6'; Output: 98; Success: false),
    (Input: '--123'; Output: 0; Success: false),
    (Input: '++123'; Output: 0; Success: false),
    (Input: '-+123'; Output: 0; Success: false),
    (Input: '+-123'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: '-2147483649'; Output: 0; Success: false),
    (Input: '-99999999999'; Output: 0; Success: false),
    (Input: '4294967295'; Output: High(LongWord); Success: true),
    (Input: '4294967296'; Output: High(LongWord); Success: false),
    (Input: '99999999999'; Output: High(LongWord); Success: false));

  { the same with 64 bits }
  StringToInt64Cases: array[0..30] of TInt64Case = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 42; Success: true),
    (Input: '-2147483648'; Output: Low(LongInt); Success: true),
    (Input: '2147483647'; Output: High(LongInt); Success: true),
    (Input: '-2147483649'; Output: -2147483649; Success: true),
    (Input: '-99999999999'; Output: -99999999999; Success: true),
    (Input: '2147483648'; Output: 2147483648; Success: true),
    (Input: '99999999999'; Output: 99999999999; Success: true),
    (Input: '9223372036854775807'; Output: High(Int64); Success: true),
    (Input: '-9223372036854775808'; Output: Low(Int64); Success: true),
    (Input: '09'; Output: 9; Success: true),
    (Input: '-09'; Output: -9; Success: true),
    (Input: ''; Output: 0; Success: false),
    (Input: ' 42'; Output: 42; Success: false),
    (Input: '42 '; Output: 42; Success: false),
    (Input: '0x42'; Output: 0; Success: false),
    (Input: #9#10#11#12#13' 42'; Output: 42; Success: false),
    (Input: 'blah42'; Output: 0; Success: false),
    (Input: '42blah'; Output: 42; Success: false),
    (Input: 'blah42blah'; Output: 0; Success: false),
    (Input: '-273.15'; Output: -273; Success: false),
    (Input: '+98.6'; Output: 98; Success: false),
    (Input: '--123'; Output: 0; Success: false),
    (Input: '++123'; Output: 0; Success: false),
    (Input: '-+123'; Output: 0; Success: false),
    (Input: '+-123'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: '-9223372036854775809'; Output: Low(Int64); Success: false),
    (Input: '-99999999999999999999'; Output: Low(Int64); Success: false),
    (Input: '9223372036854775808'; Output: High(Int64); Success: false),
    (Input: '99999999999999999999'; Output: High(Int64); Success: false));

  { and without a sign }
  StringToUint64Cases: array[0..32] of TUint64Case = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 42; Success: true),
    (Input: '-2147483648'; Output: 0; Success: false),
    (Input: '2147483647'; Output: High(LongInt); Success: true),
    (Input: '-2147483649'; Output: 0; Success: false),
    (Input: '-99999999999'; Output: 0; Success: false),
    (Input: '2147483648'; Output: 2147483648; Success: true),
    (Input: '99999999999'; Output: 99999999999; Success: true),
    (Input: '9223372036854775807'; Output: High(Int64); Success: true),
    (Input: '-9223372036854775808'; Output: 0; Success: false),
    (Input: '09'; Output: 9; Success: true),
    (Input: '-09'; Output: 0; Success: false),
    (Input: ''; Output: 0; Success: false),
    (Input: ' 42'; Output: 42; Success: false),
    (Input: '42 '; Output: 42; Success: false),
    (Input: '0x42'; Output: 0; Success: false),
    (Input: #9#10#11#12#13' 42'; Output: 42; Success: false),
    (Input: 'blah42'; Output: 0; Success: false),
    (Input: '42blah'; Output: 42; Success: false),
    (Input: 'blah42blah'; Output: 0; Success: false),
    (Input: '-273.15'; Output: 0; Success: false),
    (Input: '+98.6'; Output: 98; Success: false),
    (Input: '--123'; Output: 0; Success: false),
    (Input: '++123'; Output: 0; Success: false),
    (Input: '-+123'; Output: 0; Success: false),
    (Input: '+-123'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: '-9223372036854775809'; Output: 0; Success: false),
    (Input: '-99999999999999999999'; Output: 0; Success: false),
    (Input: '9223372036854775808'; Output: QWord(9223372036854775808); Success: true),
    (Input: '99999999999999999999'; Output: High(QWord); Success: false),
    (Input: '18446744073709551615'; Output: High(QWord); Success: true),
    (Input: '18446744073709551616'; Output: High(QWord); Success: false));

  { the kind for sizes, which has 32 or 64 bits }
  StringToSizeTCases: array[0..29] of TUint64Case = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 42; Success: true),
    (Input: '-2147483648'; Output: 0; Success: false),
    (Input: '2147483647'; Output: High(LongInt); Success: true),
    (Input: '-2147483649'; Output: 0; Success: false),
    (Input: '-99999999999'; Output: 0; Success: false),
    (Input: '2147483648'; Output: 2147483648; Success: true),
    (Input: '99999999999'; Output: 99999999999; Success: true),
    (Input: '-9223372036854775808'; Output: 0; Success: false),
    (Input: '09'; Output: 9; Success: true),
    (Input: '-09'; Output: 0; Success: false),
    (Input: ''; Output: 0; Success: false),
    (Input: ' 42'; Output: 42; Success: false),
    (Input: '42 '; Output: 42; Success: false),
    (Input: '0x42'; Output: 0; Success: false),
    (Input: #9#10#11#12#13' 42'; Output: 42; Success: false),
    (Input: 'blah42'; Output: 0; Success: false),
    (Input: '42blah'; Output: 42; Success: false),
    (Input: 'blah42blah'; Output: 0; Success: false),
    (Input: '-273.15'; Output: 0; Success: false),
    (Input: '+98.6'; Output: 98; Success: false),
    (Input: '--123'; Output: 0; Success: false),
    (Input: '++123'; Output: 0; Success: false),
    (Input: '-+123'; Output: 0; Success: false),
    (Input: '+-123'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: '-9223372036854775809'; Output: 0; Success: false),
    (Input: '-99999999999999999999'; Output: 0; Success: false),
    (Input: '999999999999999999999999'; Output: High(SizeUInt); Success: false),
    (Input: SizeTMaxString; Output: High(SizeUInt); Success: true));

  { to the base 16, with 0x in front or without }
  HexStringToIntCases: array[0..28] of TInt64Case = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 66; Success: true),
    (Input: '-42'; Output: -66; Success: true),
    (Input: '+42'; Output: 66; Success: true),
    (Input: '7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-80000000'; Output: Low(LongInt); Success: true),
    (Input: '80000000'; Output: High(LongInt); Success: false),
    (Input: '-80000001'; Output: Low(LongInt); Success: false),
    (Input: '0x42'; Output: 66; Success: true),
    (Input: '-0x42'; Output: -66; Success: true),
    (Input: '+0x42'; Output: 66; Success: true),
    (Input: '0x7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-0x80000000'; Output: Low(LongInt); Success: true),
    (Input: '-80000000'; Output: Low(LongInt); Success: true),
    (Input: '80000000'; Output: High(LongInt); Success: false),
    (Input: '-80000001'; Output: Low(LongInt); Success: false),
    (Input: '0x0f'; Output: 15; Success: true),
    (Input: '0f'; Output: 15; Success: true),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: #9#10#11#12#13' 0x45'; Output: $45; Success: false),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: '45 '; Output: $45; Success: false),
    (Input: '45:'; Output: $45; Success: false),
    (Input: 'efgh'; Output: $ef; Success: false),
    (Input: '0xefgh'; Output: $ef; Success: false),
    (Input: 'hgfe'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: ''; Output: 0; Success: false),
    (Input: '0x'; Output: 0; Success: false));

  { the same without a sign }
  HexStringToUIntCases: array[0..36] of TUintCase = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: $42; Success: true),
    (Input: '-42'; Output: 0; Success: false),
    (Input: '+42'; Output: $42; Success: true),
    (Input: '7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-80000000'; Output: 0; Success: false),
    (Input: 'ffffffff'; Output: $ffffffff; Success: true),
    (Input: 'DeadBeef'; Output: $deadbeef; Success: true),
    (Input: '0x42'; Output: $42; Success: true),
    (Input: '-0x42'; Output: 0; Success: false),
    (Input: '+0x42'; Output: $42; Success: true),
    (Input: '0x7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-0x80000000'; Output: 0; Success: false),
    (Input: '0xffffffff'; Output: High(LongWord); Success: true),
    (Input: '0XDeadBeef'; Output: $deadbeef; Success: true),
    (Input: '0x7fffffffffffffff'; Output: High(LongWord); Success: false),
    (Input: '-0x8000000000000000'; Output: 0; Success: false),
    (Input: '0x8000000000000000'; Output: High(LongWord); Success: false),
    (Input: '-0x8000000000000001'; Output: 0; Success: false),
    (Input: '0xFFFFFFFFFFFFFFFF'; Output: High(LongWord); Success: false),
    (Input: 'FFFFFFFFFFFFFFFF'; Output: High(LongWord); Success: false),
    (Input: '0x0000000000000000'; Output: 0; Success: true),
    (Input: '0000000000000000'; Output: 0; Success: true),
    (Input: '1FFFFFFFFFFFFFFFF'; Output: High(LongWord); Success: false),
    (Input: '0x0f'; Output: $0f; Success: true),
    (Input: '0f'; Output: $0f; Success: true),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: #9#10#11#12#13' 0x45'; Output: $45; Success: false),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: '45 '; Output: $45; Success: false),
    (Input: '45:'; Output: $45; Success: false),
    (Input: 'efgh'; Output: $ef; Success: false),
    (Input: '0xefgh'; Output: $ef; Success: false),
    (Input: 'hgfe'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: ''; Output: 0; Success: false),
    (Input: '0x'; Output: 0; Success: false));

  { with 64 bits }
  HexStringToInt64Cases: array[0..33] of TInt64Case = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 66; Success: true),
    (Input: '-42'; Output: -66; Success: true),
    (Input: '+42'; Output: 66; Success: true),
    (Input: '40acd88557b'; Output: 4444444448123; Success: true),
    (Input: '7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-80000000'; Output: Low(LongInt); Success: true),
    (Input: 'ffffffff'; Output: $ffffffff; Success: true),
    (Input: 'DeadBeef'; Output: $deadbeef; Success: true),
    (Input: '0x42'; Output: 66; Success: true),
    (Input: '-0x42'; Output: -66; Success: true),
    (Input: '+0x42'; Output: 66; Success: true),
    (Input: '0x40acd88557b'; Output: 4444444448123; Success: true),
    (Input: '0x7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-0x80000000'; Output: Low(LongInt); Success: true),
    (Input: '0xffffffff'; Output: $ffffffff; Success: true),
    (Input: '0XDeadBeef'; Output: $deadbeef; Success: true),
    (Input: '0x7fffffffffffffff'; Output: High(Int64); Success: true),
    (Input: '-0x8000000000000000'; Output: Low(Int64); Success: true),
    (Input: '0x8000000000000000'; Output: High(Int64); Success: false),
    (Input: '-0x8000000000000001'; Output: Low(Int64); Success: false),
    (Input: '0x0f'; Output: 15; Success: true),
    (Input: '0f'; Output: 15; Success: true),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: #9#10#11#12#13' 0x45'; Output: $45; Success: false),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: '45 '; Output: $45; Success: false),
    (Input: '45:'; Output: $45; Success: false),
    (Input: 'efgh'; Output: $ef; Success: false),
    (Input: '0xefgh'; Output: $ef; Success: false),
    (Input: 'hgfe'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: ''; Output: 0; Success: false),
    (Input: '0x'; Output: 0; Success: false));

  { with 64 bits and without a sign }
  HexStringToUInt64Cases: array[0..38] of TUint64Case = (
    (Input: '0'; Output: 0; Success: true),
    (Input: '42'; Output: 66; Success: true),
    (Input: '-42'; Output: 0; Success: false),
    (Input: '+42'; Output: 66; Success: true),
    (Input: '40acd88557b'; Output: 4444444448123; Success: true),
    (Input: '7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-80000000'; Output: 0; Success: false),
    (Input: 'ffffffff'; Output: $ffffffff; Success: true),
    (Input: 'DeadBeef'; Output: $deadbeef; Success: true),
    (Input: '0x42'; Output: 66; Success: true),
    (Input: '-0x42'; Output: 0; Success: false),
    (Input: '+0x42'; Output: 66; Success: true),
    (Input: '0x40acd88557b'; Output: 4444444448123; Success: true),
    (Input: '0x7fffffff'; Output: High(LongInt); Success: true),
    (Input: '-0x80000000'; Output: 0; Success: false),
    (Input: '0xffffffff'; Output: $ffffffff; Success: true),
    (Input: '0XDeadBeef'; Output: $deadbeef; Success: true),
    (Input: '0x7fffffffffffffff'; Output: High(Int64); Success: true),
    (Input: '-0x8000000000000000'; Output: 0; Success: false),
    (Input: '0x8000000000000000'; Output: QWord($8000000000000000); Success: true),
    (Input: '-0x8000000000000001'; Output: 0; Success: false),
    (Input: '0xFFFFFFFFFFFFFFFF'; Output: High(QWord); Success: true),
    (Input: 'FFFFFFFFFFFFFFFF'; Output: High(QWord); Success: true),
    (Input: '0x0000000000000000'; Output: 0; Success: true),
    (Input: '0000000000000000'; Output: 0; Success: true),
    (Input: '1FFFFFFFFFFFFFFFF'; Output: High(QWord); Success: false),
    (Input: '0x0f'; Output: 15; Success: true),
    (Input: '0f'; Output: 15; Success: true),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: #9#10#11#12#13' 0x45'; Output: $45; Success: false),
    (Input: ' 45'; Output: $45; Success: false),
    (Input: '45 '; Output: $45; Success: false),
    (Input: '45:'; Output: $45; Success: false),
    (Input: 'efgh'; Output: $ef; Success: false),
    (Input: '0xefgh'; Output: $ef; Success: false),
    (Input: 'hgfe'; Output: 0; Success: false),
    (Input: '-'; Output: 0; Success: false),
    (Input: ''; Output: 0; Success: false),
    (Input: '0x'; Output: 0; Success: false));

  { each two letters are a byte }
  BytesCases: array[0..15] of TBytesCase = (
    (Input: '0'; Output: ''; OutputLen: 0; Success: false),
    (Input: '00'; Output: #0; OutputLen: 1; Success: true),
    (Input: '42'; Output: #$42; OutputLen: 1; Success: true),
    (Input: '-42'; Output: ''; OutputLen: 0; Success: false),
    (Input: '+42'; Output: ''; OutputLen: 0; Success: false),
    (Input: '7fffffff'; Output: #$7F#$FF#$FF#$FF; OutputLen: 4; Success: true),
    (Input: '80000000'; Output: #$80#0#0#0; OutputLen: 4; Success: true),
    (Input: 'deadbeef'; Output: #$DE#$AD#$BE#$EF; OutputLen: 4; Success: true),
    (Input: 'DeadBeef'; Output: #$DE#$AD#$BE#$EF; OutputLen: 4; Success: true),
    (Input: '0x42'; Output: ''; OutputLen: 0; Success: false),
    (Input: '0f'; Output: #15; OutputLen: 1; Success: true),
    (Input: '45  '; Output: #$45; OutputLen: 1; Success: false),
    (Input: 'efgh'; Output: #$EF; OutputLen: 1; Success: false),
    (Input: ''; Output: ''; OutputLen: 0; Success: false),
    (Input: '0123456789ABCDEF'; Output: #1#$23#$45#$67#$89#$AB#$CD#$EF; OutputLen: 8; Success: true),
    (Input: '0123456789ABCDEF012345'; Output: #1#$23#$45#$67#$89#$AB#$CD#$EF#1#$23#$45; OutputLen: 11; Success: true));

  { with a point, with an exponent, and with something wrong in them }
  StringToDoubleCases: array[0..56] of TDoubleCase = (
    (Input: '0'; Output: 0.0; Success: true),
    (Input: '+0'; Output: 0.0; Success: true),
    (Input: '-0'; Output: 0.0; Success: true),
    (Input: '0.0'; Output: 0.0; Success: true),
    (Input: '000000000000000000000000000000.0'; Output: 0.0; Success: true),
    (Input: '0.000000000000000000000000000'; Output: 0.0; Success: true),
    (Input: '42'; Output: 42.0; Success: true),
    (Input: '-42'; Output: -42.0; Success: true),
    (Input: '123.45'; Output: 123.45; Success: true),
    (Input: '-123.45'; Output: -123.45; Success: true),
    (Input: '+123.45'; Output: 123.45; Success: true),
    (Input: '2.99792458e8'; Output: 299792458.0; Success: true),
    (Input: '149597870.691E+3'; Output: 149597870691.0; Success: true),
    (Input: '6.'; Output: 6.0; Success: true),
    (Input: '9e307'; Output: 9e307; Success: true),
    (Input: '1.7976e308'; Output: 1.7976e308; Success: true),
    (Input: '1.7977e308'; Output: Infinity; Success: false),
    (Input: '1.797693134862315807e+308'; Output: Infinity; Success: true),
    (Input: '1.797693134862315808e+308'; Output: Infinity; Success: false),
    (Input: '9e308'; Output: Infinity; Success: false),
    (Input: '9e309'; Output: Infinity; Success: false),
    (Input: '9e999'; Output: Infinity; Success: false),
    (Input: '9e1999'; Output: Infinity; Success: false),
    (Input: '9e19999'; Output: Infinity; Success: false),
    (Input: '9e99999999999999999999'; Output: Infinity; Success: false),
    (Input: '-9e307'; Output: -9e307; Success: true),
    (Input: '-1.7976e308'; Output: -1.7976e308; Success: true),
    (Input: '-1.7977e308'; Output: -Infinity; Success: false),
    (Input: '-1.797693134862315807e+308'; Output: -Infinity; Success: true),
    (Input: '-1.797693134862315808e+308'; Output: -Infinity; Success: false),
    (Input: '-9e308'; Output: -Infinity; Success: false),
    (Input: '-9e309'; Output: -Infinity; Success: false),
    (Input: '-9e999'; Output: -Infinity; Success: false),
    (Input: '-9e1999'; Output: -Infinity; Success: false),
    (Input: '-9e19999'; Output: -Infinity; Success: false),
    (Input: '-9e99999999999999999999'; Output: -Infinity; Success: false),
    (Input: '1e-2'; Output: 0.01; Success: true),
    (Input: '42 '; Output: 42.0; Success: false),
    (Input: ' 1e-2'; Output: 0.01; Success: false),
    (Input: '1e-2 '; Output: 0.01; Success: false),
    (Input: '-1E-7'; Output: -0.0000001; Success: true),
    (Input: '01e02'; Output: 100; Success: true),
    (Input: '2.3e15'; Output: 2.3e15; Success: true),
    (Input: '100e-309'; Output: 100e-309; Success: true),
    (Input: #9#10#11#12#13' -123.45e2'; Output: -12345.0; Success: false),
    (Input: '+123 e4'; Output: 123.0; Success: false),
    (Input: '123e '; Output: 123.0; Success: false),
    (Input: '123e'; Output: 123.0; Success: false),
    (Input: '10.5px'; Output: 10.5; Success: false),
    (Input: '11.5e2em'; Output: 1150; Success: false),
    (Input: ' 2.99'; Output: 2.99; Success: false),
    (Input: '1e3.4'; Output: 1000.0; Success: false),
    (Input: 'nothing'; Output: 0.0; Success: false),
    (Input: '-'; Output: 0.0; Success: false),
    (Input: '+'; Output: 0.0; Success: false),
    (Input: ''; Output: 0.0; Success: false),
    (Input: '-0.0010000000000000000000000000000000000000001e-256'; Output: -1.0000000000000001e-259; Success: true));

  { a double as text, as short as it can be }
  DoubleToStringCases: array[0..7] of TDoubleToString = (
    (Input: 0.0; Expected: '0'),
    (Input: 0.5; Expected: '0.5'),
    (Input: 1.25; Expected: '1.25'),
    (Input: 1.33518e+12; Expected: '1.33518e+12'),
    (Input: 1.33489e+12; Expected: '1.33489e+12'),
    (Input: 1.33505e+12; Expected: '1.33505e+12'),
    (Input: 1.33545e+9; Expected: '1335450000'),
    (Input: 1.33503e+9; Expected: '1335030000'));

  { with a fixed number of digits behind the point }
  FixedCases: array[0..5] of TFixedCase = (
    (Input: 0.0; Digits: 0; Expected: '0'),
    (Input: 0.0; Digits: 3; Expected: '0.000'),
    (Input: 0.5; Digits: 3; Expected: '0.500'),
    (Input: 1.25; Digits: 3; Expected: '1.250'),
    (Input: 1.33518; Digits: 3; Expected: '1.335'),
    (Input: 1.33578; Digits: 3; Expected: '1.336'));

  { numbers that other libraries have read wrongly, and the bits that are
    right }
  StrtodCases: array[0..22] of TStrtodCase = (
    (Input: '9214843084008499'; Output: $43405e6cec57761a),
    (Input: '0.500000000000000166533453693773481063544750213623046875'; Output: $3fe0000000000002),
    (Input: '30078505129381147446200'; Output: $44997a3c7271b021),
    (Input: '1777820000000000000001'; Output: $4458180d5bad2e3e),
    (Input: '0.500000000000000166547006220929549868969843373633921146392822265625'; Output: $3fe0000000000002),
    (Input: '0.50000000000000016656055874808561867439493653364479541778564453125'; Output: $3fe0000000000002),
    (Input: '0.3932922657273'; Output: $3fd92bb352c4623a),
    (Input: '0.500000000000000166533453693773481063544750213623046875'; Output: $3fe0000000000002),
    (Input: '3.518437208883201171875e13'; Output: $42c0000000000002),
    (Input: '62.5364939768271845828'; Output: $404f44abd5aa7ca4),
    (Input: '8.10109172351e-10'; Output: $3e0bd5cbaef0fd0c),
    (Input: '1.50000000000000011102230246251565404236316680908203125'; Output: $3ff8000000000000),
    (Input: '9007199254740991.4999999999999999999999999999999995'; Output: $433fffffffffffff),
    (Input: '1e-23'; Output: $3b282db34012b251),
    (Input: '8.533e+68'; Output: $4e3fa69165a8eea2),
    (Input: '4.1006e-184'; Output: $19dbe0d1c7ea60c9),
    (Input: '9.998e+307'; Output: $7fe1cc0a350ca87b),
    (Input: '9.9538452227e-280'; Output: $0602117ae45cde43),
    (Input: '6.47660115e-260'; Output: $0a1fdd9e333badad),
    (Input: '7.4e+47'; Output: $49e033d7eca0adef),
    (Input: '5.92e+48'; Output: $4a1033d7eca0adef),
    (Input: '7.35e+66'; Output: $4dd172b70eababa9),
    (Input: '8.32116e+55'; Output: $4b8b2628393e02cd));

{ with and without a sign, in both kinds of strings }
procedure TestNumberToString;
var i: LongInt;
begin
  for i := 0 to High(IntTests) do
    with IntTests[i] do
    begin
      EXPECT_EQ(Signed, NumberToString(LongInt(Num)));
      EXPECT_EQ(UTF8ToUTF16(Signed), NumberToString16(LongInt(Num)));
      EXPECT_EQ(Unsigned, NumberToString(LongWord(Num and $FFFFFFFF)));
      EXPECT_EQ(UTF8ToUTF16(Unsigned), NumberToString16(LongWord(Num and $FFFFFFFF)));
    end;
  for i := 0 to High(Int64Tests) do
    with Int64Tests[i] do
    begin
      EXPECT_EQ(Signed, NumberToString(Num));
      EXPECT_EQ(UTF8ToUTF16(Signed), NumberToString16(Num));
      EXPECT_EQ(Unsigned, NumberToString(QWord(Num)));
      EXPECT_EQ(UTF8ToUTF16(Unsigned), NumberToString16(QWord(Num)));
    end;
end;

procedure TestUint64ToString;
var i: LongInt;
begin
  for i := 0 to High(Uint64ToStringCases) do
    EXPECT_EQ(Uint64ToStringCases[i].Output, NumberToString(Uint64ToStringCases[i].Input));
end;

procedure TestSizeTToString;
var i: LongInt;
begin
  for i := 0 to High(SizeTToStringCases) do
    EXPECT_EQ(SizeTToStringCases[i].Output, NumberToString(SizeUInt(SizeTToStringCases[i].Input)));
end;

{ from a text to a number, whether it is right or not }
procedure TestStringToInt;
var i: LongInt; Output: LongInt;
begin
  for i := 0 to High(StringToIntCases) do
    with StringToIntCases[i] do
    begin
      EXPECT_EQ(Ord(Success), Ord(StringToInt(SV(Input), Output)), Input);
      EXPECT_EQ(Int64(StringToIntCases[i].Output), Int64(Output), Input);
      EXPECT_EQ(Ord(Success), Ord(StringToInt(SV(UTF8ToUTF16(Input)), Output)), Input);
      EXPECT_EQ(Int64(StringToIntCases[i].Output), Int64(Output), Input);
    end;
  { a zero does not end it }
  EXPECT_FALSE(StringToInt(SV('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  EXPECT_FALSE(StringToInt(u('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  { digits, but not ASCII's }
  EXPECT_FALSE(StringToInt(u(#$FF4D'42'), Output));
  EXPECT_EQ(0, Output);
end;

procedure TestStringToUint;
var i: LongInt; Output: LongWord;
begin
  for i := 0 to High(StringToUintCases) do
    with StringToUintCases[i] do
    begin
      EXPECT_EQ(Ord(Success), Ord(StringToUint(SV(Input), Output)), Input);
      EXPECT_EQ(Int64(StringToUintCases[i].Output), Int64(Output), Input);
      EXPECT_EQ(Ord(Success), Ord(StringToUint(SV(UTF8ToUTF16(Input)), Output)), Input);
      EXPECT_EQ(Int64(StringToUintCases[i].Output), Int64(Output), Input);
    end;
  { a zero does not end it }
  EXPECT_FALSE(StringToUint(SV('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  EXPECT_FALSE(StringToUint(u('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  { digits, but not ASCII's }
  EXPECT_FALSE(StringToUint(u(#$FF4D'42'), Output));
  EXPECT_EQ(0, Output);
end;

procedure TestStringToInt64;
var i: LongInt; Output: Int64;
begin
  for i := 0 to High(StringToInt64Cases) do
    with StringToInt64Cases[i] do
    begin
      EXPECT_EQ(Ord(Success), Ord(StringToInt64(SV(Input), Output)), Input);
      EXPECT_EQ(Int64(StringToInt64Cases[i].Output), Int64(Output), Input);
      EXPECT_EQ(Ord(Success), Ord(StringToInt64(SV(UTF8ToUTF16(Input)), Output)), Input);
      EXPECT_EQ(Int64(StringToInt64Cases[i].Output), Int64(Output), Input);
    end;
  { a zero does not end it }
  EXPECT_FALSE(StringToInt64(SV('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  EXPECT_FALSE(StringToInt64(u('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
end;

procedure TestStringToUint64;
var i: LongInt; Output: QWord;
begin
  for i := 0 to High(StringToUint64Cases) do
    with StringToUint64Cases[i] do
    begin
      EXPECT_EQ(Ord(Success), Ord(StringToUint64(SV(Input), Output)), Input);
      EXPECT_EQ(Int64(StringToUint64Cases[i].Output), Int64(Output), Input);
      EXPECT_EQ(Ord(Success), Ord(StringToUint64(SV(UTF8ToUTF16(Input)), Output)), Input);
      EXPECT_EQ(Int64(StringToUint64Cases[i].Output), Int64(Output), Input);
    end;
  { a zero does not end it }
  EXPECT_FALSE(StringToUint64(SV('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  EXPECT_FALSE(StringToUint64(u('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
end;

procedure TestStringToSizeT;
var i: LongInt; Output: SizeUInt;
begin
  for i := 0 to High(StringToSizeTCases) do
    with StringToSizeTCases[i] do
    begin
      EXPECT_EQ(Ord(Success), Ord(StringToSizeT(SV(Input), Output)), Input);
      EXPECT_EQ(Int64(StringToSizeTCases[i].Output), Int64(Output), Input);
      EXPECT_EQ(Ord(Success), Ord(StringToSizeT(SV(UTF8ToUTF16(Input)), Output)), Input);
      EXPECT_EQ(Int64(StringToSizeTCases[i].Output), Int64(Output), Input);
    end;
  { a zero does not end it }
  EXPECT_FALSE(StringToSizeT(SV('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
  EXPECT_FALSE(StringToSizeT(u('6'#0'6'), Output));
  EXPECT_EQ(6, Output);
end;

procedure TestHexStringToInt;
var i: LongInt; Output: LongInt;
begin
  for i := 0 to High(HexStringToIntCases) do
  begin
    EXPECT_EQ(Ord(HexStringToIntCases[i].Success), Ord(HexStringToInt(SV(HexStringToIntCases[i].Input), Output)), HexStringToIntCases[i].Input);
    EXPECT_EQ(Int64(HexStringToIntCases[i].Output), Int64(Output), HexStringToIntCases[i].Input);
  end;
  { nor does it end here }
  EXPECT_FALSE(HexStringToInt(SV('0xc0ffee'#0'9'), Output));
  EXPECT_EQ($C0FFEE, Output);
end;

procedure TestHexStringToUInt;
var i: LongInt; Output: LongWord;
begin
  for i := 0 to High(HexStringToUIntCases) do
  begin
    EXPECT_EQ(Ord(HexStringToUIntCases[i].Success), Ord(HexStringToUInt(SV(HexStringToUIntCases[i].Input), Output)), HexStringToUIntCases[i].Input);
    EXPECT_EQ(Int64(HexStringToUIntCases[i].Output), Int64(Output), HexStringToUIntCases[i].Input);
  end;
  EXPECT_FALSE(HexStringToUInt(SV('0xc0ffee'#0'9'), Output));
  EXPECT_EQ($C0FFEE, Output);
end;

procedure TestHexStringToInt64;
var i: LongInt; Output: Int64;
begin
  for i := 0 to High(HexStringToInt64Cases) do
  begin
    EXPECT_EQ(Ord(HexStringToInt64Cases[i].Success), Ord(HexStringToInt64(SV(HexStringToInt64Cases[i].Input), Output)), HexStringToInt64Cases[i].Input);
    EXPECT_EQ(Int64(HexStringToInt64Cases[i].Output), Int64(Output), HexStringToInt64Cases[i].Input);
  end;
  EXPECT_FALSE(HexStringToInt64(SV('0xc0ffee'#0'9'), Output));
  EXPECT_EQ($C0FFEE, Output);
end;

procedure TestHexStringToUInt64;
var i: LongInt; Output: QWord;
begin
  for i := 0 to High(HexStringToUInt64Cases) do
  begin
    EXPECT_EQ(Ord(HexStringToUInt64Cases[i].Success), Ord(HexStringToUInt64(SV(HexStringToUInt64Cases[i].Input), Output)), HexStringToUInt64Cases[i].Input);
    EXPECT_EQ(Int64(HexStringToUInt64Cases[i].Output), Int64(Output), HexStringToUInt64Cases[i].Input);
  end;
  EXPECT_FALSE(HexStringToUInt64(SV('0xc0ffee'#0'9'), Output));
  EXPECT_EQ($C0FFEE, Output);
end;

{ into a string, and into memory of a given size }
procedure TestHexStringToBytesStringSpan;
var i, k, Half: LongInt; Output: RawByteString; Span: array[0..15] of Byte;
begin
  for i := 0 to High(BytesCases) do
    with BytesCases[i] do
    begin
      EXPECT_EQ(Ord(Success), Ord(HexStringToString(SV(Input), Output)), Input);
      { also when it is wrong, what was read until then is there }
      EXPECT_EQ(SV(BytesCases[i].Output).Substr(0, OutputLen), Output, Input);
      Half := Length(Input) div 2;
      FillChar(Span, SizeOf(Span), 0);
      EXPECT_EQ(Ord(Success), Ord(HexStringToSpan(SV(Input), @Span, Half)), Input);
      for k := 0 to Half - 1 do
        if k < OutputLen then EXPECT_EQ(Ord(BytesCases[i].Output[k + 1]), Span[k], Input) else EXPECT_EQ(0, Span[k], Input);
      { a place too few, or too many }
      if Half > 0 then EXPECT_FALSE(HexStringToSpan(SV(Input), @Span, Half - 1), Input);
      EXPECT_FALSE(HexStringToSpan(SV(Input), @Span, Half + 1), Input);
    end;
end;

procedure TestStringToDouble;
var i: LongInt; Output: Double;
begin
  for i := 0 to High(StringToDoubleCases) do
  begin
    EXPECT_EQ(Ord(StringToDoubleCases[i].Success),
      Ord(StringToDouble(SV(StringToDoubleCases[i].Input), Output)), StringToDoubleCases[i].Input);
    EXPECT_DOUBLE_EQ(StringToDoubleCases[i].Output, Output, StringToDoubleCases[i].Input);
  end;
  EXPECT_FALSE(StringToDouble(SV('3.14'#0'159'), Output));
  EXPECT_DOUBLE_EQ(3.14, Output);
end;

{ the shortest text that gives the same number again }
procedure TestDoubleToString;
var i: LongInt;
begin
  for i := 0 to High(DoubleToStringCases) do
  begin
    EXPECT_EQ(DoubleToStringCases[i].Expected, NumberToString(DoubleToStringCases[i].Input));
    EXPECT_EQ(DoubleToStringCases[i].Expected, UTF16ToUTF8(NumberToString16(DoubleToStringCases[i].Input)));
  end;
  { two that were found in the wild }
  EXPECT_EQ(SV('1.335179083776e+12'), NumberToString(BitsToDouble($42736DEE00000000)));
  EXPECT_EQ(SV('1.33489033216e+12'), NumberToString(BitsToDouble($42736CDAA0000000)));
end;

procedure TestDoubleToStringFixedPrecision;
var i: LongInt;
begin
  for i := 0 to High(FixedCases) do
    with FixedCases[i] do
    begin
      EXPECT_EQ(Expected, NumberToStringWithFixedPrecision(Input, Digits));
      EXPECT_EQ(Expected, UTF16ToUTF8(NumberToString16WithFixedPrecision(Input, Digits)));
    end;
end;

{ the capitals first, then the small letters }
procedure TestAppendHexEncodedByte;
const Bytes: array[0..5] of Byte = (0, 1, $F, $8A, $E0, $FF);
var Hex: RawByteString; i: LongInt;
begin
  Hex := '';
  for i := 0 to High(Bytes) do
  begin
    AppendHexEncodedByte(Bytes[i], Hex);
    AppendHexEncodedByte(Bytes[i], Hex, False);
  end;
  EXPECT_EQ(SV('000001010F0f8A8aE0e0FFff'), Hex);
end;

procedure TestHexEncode;
begin
  EXPECT_EQ(SV(''), HexEncode(SV('')));
  EXPECT_EQ(SV(''), HexEncodeLower(SV('')));
  EXPECT_EQ(SV('01FF02FE038081'), HexEncode(SV(#1#$FF#2#$FE#3#$80#$81)));
  EXPECT_EQ(SV('01ff02fe038081'), HexEncodeLower(SV(#1#$FF#2#$FE#3#$80#$81)));
end;

{ to the last bit }
procedure TestStrtodFailures;
var i: LongInt; Output: Double;
begin
  for i := 0 to High(StrtodCases) do
  begin
    EXPECT_TRUE(StringToDouble(SV(StrtodCases[i].Input), Output), StrtodCases[i].Input);
    EXPECT_EQ(Int64(StrtodCases[i].Output), Int64(DoubleToBits(Output)), StrtodCases[i].Input);
  end;
end;

{ to a text and back must give the same number, and the text may not be longer
  than needed }
procedure TestRoundTrip;

  procedure Try_(Bits: QWord);
  var Back: Double; Text: RawByteString; D: LongInt; Exponent: SizeInt;
  begin
    Text := NumberToString(BitsToDouble(Bits));
    EXPECT_TRUE(StringToDouble(SV(Text), Back), Text);
    EXPECT_EQ(Int64(Bits), Int64(DoubleToBits(Back)), Text);
    { a digit less does not give the same number }
    Exponent := Pos('e', Text);
    { without an exponent the last digit may stand before the point }
    if Exponent < 4 then Exit;
    D := Exponent - 1;
    Delete(Text, D, 1);
    StringToDouble(SV(Text), Back);
    EXPECT_TRUE(DoubleToBits(Back) <> Bits, Text);
  end;

var i: LongInt; X: QWord;
begin
  { the smallest number that there is, and the ends of the ranges }
  EXPECT_EQ(SV('5e-324'), NumberToString(BitsToDouble(1)));
  EXPECT_EQ(SV('2.225073858507201e-308'), NumberToString(BitsToDouble($000FFFFFFFFFFFFF)));
  EXPECT_EQ(SV('2.2250738585072014e-308'), NumberToString(BitsToDouble($0010000000000000)));
  EXPECT_EQ(SV('1.7976931348623157e+308'), NumberToString(BitsToDouble($7FEFFFFFFFFFFFFF)));
  { above this not all whole numbers can be written as a double }
  EXPECT_EQ(SV('9007199254740992'), NumberToStringWithFixedPrecision(9007199254740992.0, 0));
  EXPECT_EQ(SV('0.1'), NumberToString(0.1));
  EXPECT_EQ(SV('0.000001'), NumberToString(1e-6));
  { below this it is written with an exponent }
  EXPECT_EQ(SV('1e-7'), NumberToString(1e-7));
  EXPECT_EQ(SV('999999999999'), NumberToString(999999999999.0));
  EXPECT_EQ(SV('-1e+12'), NumberToString(-1e12));
  { 0.1 is not exact, and with so many digits it can be seen }
  EXPECT_EQ(SV('0.1000000000000000055511151231257827021181583404541015625'),
    NumberToStringWithFixedPrecision(0.1, 55));
  { the middle goes up }
  EXPECT_EQ(SV('1'), NumberToStringWithFixedPrecision(0.5, 0));
  EXPECT_EQ(SV('0'), NumberToStringWithFixedPrecision(0.4999999999999999, 0));
  EXPECT_EQ(SV('0.000'), NumberToStringWithFixedPrecision(1e-300, 3));
  { every power of 2, and what is beside it }
  for i := 1 to 2046 do
  begin
    Try_(QWord(i) shl 52);
    Try_(QWord(i) shl 52 - 1);
    Try_(QWord(i) shl 52 + 1);
  end;
  { and any others }
  X := QWord($9E3779B97F4A7C15);
  for i := 1 to 5000 do
  begin
    X := X xor (X shl 13);
    X := X xor (X shr 7);
    X := X xor (X shl 17);
    { without endless numbers and those that are none }
    if (X shr 52) and $7FF <> $7FF then Try_(X);
  end;
end;

{ not in the original, whose library double-conversion has tests of its own }
procedure AsJavaScript;
begin
  EXPECT_EQ('100000000000000000000', NumberToEcmaString(1e20));
  EXPECT_EQ('1e+21', NumberToEcmaString(1e21));
  EXPECT_EQ('0.000001', NumberToEcmaString(1e-6));
  EXPECT_EQ('1.5e-7', NumberToEcmaString(1.5e-7));
  EXPECT_EQ('0.1', NumberToEcmaString(0.1));
  { the sign of 0 is not shown }
  EXPECT_EQ('0', NumberToEcmaString(-0.0));
  { with six digits, as C has it }
  EXPECT_EQ('1.00000e+6', NumberToPrecisionString(1e6, 6));
  EXPECT_EQ('1.00000e+6', NumberToPrecisionString(999999.5, 6));
  EXPECT_EQ('123456', NumberToPrecisionString(123456, 6));
  EXPECT_EQ('0.333333', NumberToPrecisionString(1 / 3, 6));
  EXPECT_EQ('0.00000123457', NumberToPrecisionString(0.00000123456789, 6));
  EXPECT_EQ('1.00000e-7', NumberToPrecisionString(1e-7, 6));
  EXPECT_EQ('10', NumberToPrecisionString(9.9999999, 6));
end;

procedure RegisterTests;
begin
  TEST('StringNumberConversions', 'AsJavaScript', AsJavaScript);
  TEST('StringNumberConversionsTest', 'NumberToString', @TestNumberToString);
  TEST('StringNumberConversionsTest', 'Uint64ToString', @TestUint64ToString);
  TEST('StringNumberConversionsTest', 'SizeTToString', @TestSizeTToString);
  TEST('StringNumberConversionsTest', 'StringToInt', @TestStringToInt);
  TEST('StringNumberConversionsTest', 'StringToUint', @TestStringToUint);
  TEST('StringNumberConversionsTest', 'StringToInt64', @TestStringToInt64);
  TEST('StringNumberConversionsTest', 'StringToUint64', @TestStringToUint64);
  TEST('StringNumberConversionsTest', 'StringToSizeT', @TestStringToSizeT);
  TEST('StringNumberConversionsTest', 'HexStringToInt', @TestHexStringToInt);
  TEST('StringNumberConversionsTest', 'HexStringToUInt', @TestHexStringToUInt);
  TEST('StringNumberConversionsTest', 'HexStringToInt64', @TestHexStringToInt64);
  TEST('StringNumberConversionsTest', 'HexStringToUInt64', @TestHexStringToUInt64);
  TEST('StringNumberConversionsTest', 'HexStringToBytesStringSpan', @TestHexStringToBytesStringSpan);
  TEST('StringNumberConversionsTest', 'StringToDouble', @TestStringToDouble);
  TEST('StringNumberConversionsTest', 'DoubleToString', @TestDoubleToString);
  TEST('StringNumberConversionsTest', 'DoubleToStringFixedPrecision', @TestDoubleToStringFixedPrecision);
  TEST('StringNumberConversionsTest', 'AppendHexEncodedByte', @TestAppendHexEncodedByte);
  TEST('StringNumberConversionsTest', 'HexEncode', @TestHexEncode);
  TEST('StringNumberConversionsTest', 'StrtodFailures', @TestStrtodFailures);
  TEST('StringNumberConversionsTest', 'RoundTrip', @TestRoundTrip);
end;

end.
