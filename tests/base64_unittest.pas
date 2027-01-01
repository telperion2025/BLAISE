{ base64_unittest - ported from base/base64_unittest.cc, Chromium 150.0.7871.323.
  The names are the original's. Copyright 2011 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: of Overflow, that more than MODP_B64_MAX_INPUT_LEN ends the
  program, as it would end this one too. }
unit base64_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.containers.span, base.base64, modp_b64, blaise.testing;

type
  TDecodeCase = record
    { nil if it cannot be decoded }
    Input, Forgiving, Strict: PAnsiChar;
  end;

const
  kText = 'hello world';
  kBase64Text = 'aGVsbG8gd29ybGQ=';
  kTestCases: array[0..24] of TDecodeCase = (
    { what is not in the alphabet }
    (Input: 'abc&'; Forgiving: nil; Strict: nil),
    (Input: 'ab-d'; Forgiving: nil; Strict: nil),
    { lengths that cannot be }
    (Input: 'abcde'; Forgiving: nil; Strict: nil),
    (Input: 'a'; Forgiving: nil; Strict: nil),
    { too many = }
    (Input: 'abcd='; Forgiving: nil; Strict: nil),
    (Input: 'abcd=='; Forgiving: nil; Strict: nil),
    (Input: 'abcd==='; Forgiving: nil; Strict: nil),
    (Input: 'abcd===='; Forgiving: nil; Strict: nil),
    (Input: 'abcd=============='; Forgiving: nil; Strict: nil),
    (Input: 'abcde==='; Forgiving: nil; Strict: nil),
    { nothing but = }
    (Input: '='; Forgiving: nil; Strict: nil),
    (Input: '===='; Forgiving: nil; Strict: nil),
    { good ones }
    (Input: 'abcd'; Forgiving: 'i'#$B7#$1D; Strict: 'i'#$B7#$1D),
    (Input: 'abc='; Forgiving: 'i'#$B7; Strict: 'i'#$B7),
    (Input: 'abcdefgh'; Forgiving: 'i'#$B7#$1D'y'#$F8'!'; Strict: 'i'#$B7#$1D'y'#$F8'!'),
    { only for the forgiving: not padded }
    (Input: 'abcdef'; Forgiving: 'i'#$B7#$1D'y'; Strict: nil),
    (Input: 'abc'; Forgiving: 'i'#$B7; Strict: nil),
    (Input: 'ab'; Forgiving: 'i'; Strict: nil),
    { and with spaces }
    (Input: ' a bcd'; Forgiving: 'i'#$B7#$1D; Strict: nil),
    (Input: 'ab'#9#9'c='; Forgiving: 'i'#$B7; Strict: nil),
    (Input: 'ab c'#10'defgh'; Forgiving: 'i'#$B7#$1D'y'#$F8'!'; Strict: nil),
    (Input: 'a'#9'b'#10'c'#12' d'#13; Forgiving: 'i'#$B7#$1D; Strict: nil),
    (Input: 'this should fail'; Forgiving: #$B6#$18#$AC#$B2#$1A'.'#$95#$D7#$DA#$8A; Strict: nil),
    { this is not a space of HTML's }
    (Input: 'ab'#11'cd'; Forgiving: nil; Strict: nil),
    (Input: ''; Forgiving: ''; Strict: ''));

{ there and back again }
procedure TestBasic;
var Encoded, Decoded: RawByteString;
begin
  Encoded := Base64Encode(SV(kText));
  EXPECT_EQ(SV(kBase64Text), Encoded);
  Decoded := '';
  EXPECT_TRUE(Base64Decode(SV(Encoded), Decoded));
  EXPECT_EQ(SV(kText), Decoded);
end;

{ the strict way takes only what an encoder would write, the forgiving one what
  atob takes }
procedure TestForgivingAndStrictDecode;

  procedure Check(Input, Expected: PAnsiChar; Policy: TBase64DecodePolicy);
  var Output: RawByteString;
  begin
    { it must not be touched if there is an error }
    Output := 'as it was';
    EXPECT_EQ(Expected <> nil, Base64Decode(Z(Input), Output, Policy), Input);
    if Expected <> nil then EXPECT_EQ(Z(Expected), Output, Input) else EXPECT_EQ(SV('as it was'), Output, Input);
  end;

var C: TDecodeCase;
begin
  for C in kTestCases do
  begin
    Check(C.Input, C.Forgiving, TBase64DecodePolicy.kForgiving);
    Check(C.Input, C.Strict, TBase64DecodePolicy.kStrict);
  end;
end;

{ bytes that are no text }
procedure TestBinary;
const kData: array[0..3] of Byte = ($00, $01, $FE, $FF);
var
  BinaryEncoded, WithPrefix: RawByteString;
  Decoded: TByteArray;
begin
  BinaryEncoded := Base64Encode(ByteSpan(@kData, 4));
  { the same as text }
  EXPECT_EQ(BinaryEncoded, Base64Encode(SV(#0#1#$FE#$FF)));
  EXPECT_TRUE(Base64Decode(SV(BinaryEncoded), Decoded));
  EXPECT_TRUE(SpansEqual(AsByteSpan(Decoded), ByteSpan(@kData, 4)));
  EXPECT_FALSE(Base64Decode(SV('invalid base64!'), Decoded));
  { it is added to what is there already }
  WithPrefix := 'PREFIX';
  Base64EncodeAppend(ByteSpan(@kData, 4), WithPrefix);
  EXPECT_EQ(WithPrefix, 'PREFIX' + BinaryEncoded);
end;

{ the same string may be the input and the output }
procedure TestInPlace;
var Text: RawByteString;
begin
  Text := Base64Encode(SV(kText));
  EXPECT_EQ(SV(kBase64Text), Text);
  EXPECT_TRUE(Base64Decode(SV(Text), Text));
  EXPECT_EQ(SV(kText), Text);
end;

procedure TestOverflow;
begin
  { the longest that is allowed has a length when it is encoded }
  EXPECT_TRUE(ModpB64EncodeDataLen(MODP_B64_MAX_INPUT_LEN) > MODP_B64_MAX_INPUT_LEN);
end;

procedure RegisterTests;
begin
  TEST('Base64Test', 'Basic', @TestBasic);
  TEST('Base64Test', 'ForgivingAndStrictDecode', @TestForgivingAndStrictDecode);
  TEST('Base64Test', 'Binary', @TestBinary);
  TEST('Base64Test', 'InPlace', @TestInPlace);
  TEST('Base64Test', 'Overflow', @TestOverflow);
end;

end.
