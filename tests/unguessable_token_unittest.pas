{ unguessable_token_unittest - ported from base/unguessable_token_unittest.cc, Chromium 150.0.7871.323.
  The names are the original's. Copyright 2016 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Different here: there are no streams, which would write the token with ( )
  around it. }
unit unguessable_token_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.hash.hash, base.unguessable_token, blaise.testing;

{ from two halves; it must not be refused }
function Token_(High, Low: QWord): TUnguessableToken;
begin
  EXPECT_TRUE(TUnguessableToken.Deserialize(High, Low, Result));
end;

{ it may not be true in both directions }
procedure TestSmallerThanOperator(const A, B: TUnguessableToken);
begin
  EXPECT_TRUE(A < B);
  EXPECT_FALSE(B < A);
end;

{ each of the 128 bits makes another token }
procedure TestVerifyEveryBit;
var
  Token: TUnguessableToken;
  I: LongInt;
begin
  Token := Token_(1, 2);
  for I := 0 to 63 do
  begin
    EXPECT_FALSE(Token = Token_(1 xor (QWord(1) shl I), 2));
    EXPECT_FALSE(Token = Token_(1, 2 xor (QWord(1) shl I)));
  end;
end;

{ also with the one that is empty }
procedure TestVerifyEqualityOperators;
var Token, SameToken, DiffToken, EmptyToken: TUnguessableToken;
begin
  Token := Token_(1, 2);
  SameToken := Token_(1, 2);
  DiffToken := Token_(1, 3);
  EmptyToken := TUnguessableToken.Null;
  EXPECT_TRUE(Token = Token);
  EXPECT_FALSE(Token <> Token);
  EXPECT_TRUE(Token = SameToken);
  EXPECT_FALSE(Token <> SameToken);
  EXPECT_FALSE(Token = DiffToken);
  EXPECT_FALSE(DiffToken = Token);
  EXPECT_TRUE(Token <> DiffToken);
  EXPECT_TRUE(DiffToken <> Token);
  EXPECT_TRUE(EmptyToken = EmptyToken);
  EXPECT_FALSE(EmptyToken <> EmptyToken);
  EXPECT_FALSE(Token = EmptyToken);
  EXPECT_TRUE(Token <> EmptyToken);
  EXPECT_FALSE(SameToken = EmptyToken);
  EXPECT_TRUE(SameToken <> EmptyToken);
  EXPECT_FALSE(DiffToken = EmptyToken);
  EXPECT_TRUE(DiffToken <> EmptyToken);
end;

{ a new one is never empty }
procedure TestVerifyConstructors;
var Token, CopiedToken, Uninitialized: TUnguessableToken;
begin
  Token := TUnguessableToken.Create_;
  EXPECT_FALSE(Token.IsEmpty);
  CopiedToken := Token;
  EXPECT_FALSE(CopiedToken.IsEmpty);
  EXPECT_TRUE(Token = CopiedToken);
  EXPECT_TRUE(Uninitialized.IsEmpty);
  EXPECT_TRUE(TUnguessableToken.Null.IsEmpty);
end;

{ to numbers and back }
procedure TestVerifySerialization;
var
  Token: TUnguessableToken;
  High, Low: QWord;
begin
  Token := TUnguessableToken.Create_;
  High := Token.GetHighForSerialization;
  Low := Token.GetLowForSerialization;
  EXPECT_TRUE(High <> 0);
  EXPECT_TRUE(Low <> 0);
  EXPECT_TRUE(Token = Token_(High, Low));
end;

procedure TestVerifyToString1;
begin
  EXPECT_EQ(SV('1234567890ABCDEFFEDCBA0987654321'), Token_($1234567890ABCDEF, QWord($FEDCBA0987654321)).ToString);
end;

procedure TestVerifyToString2;
begin
  EXPECT_EQ(SV('00000000000001230000000000000ABC'), Token_($123, $ABC).ToString);
end;

{ without the zeroes in front these two would be the same }
procedure TestVerifyToStringUniqueness;
begin
  EXPECT_TRUE(Token_($0000000012345678, $0000000123456789).ToString <>
    Token_($0000000123456781, $0000000023456789).ToString);
end;

{ 0 is no token, as anybody could guess it }
procedure TestVerifyDeserializeZeroes;
var Token: TUnguessableToken;
begin
  EXPECT_FALSE(TUnguessableToken.Deserialize(0, 0, Token));
end;

procedure TestVerifyDeserializeFromString;
var Token: TUnguessableToken;
begin
  EXPECT_TRUE(TUnguessableToken.DeserializeFromString(SV('00000000000000010000000000000002'), Token));
  EXPECT_TRUE(Token = TUnguessableToken.CreateForTesting(1, 2));
end;

{ too short, no digits, small letters, and 0 }
procedure TestVerifyDeserializeFromInvalidString;
const
  kInvalid: array[0..3] of PAnsiChar = ('1234', 'XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX',
    '0123456789abcdef0123456789abcdef', '00000000000000000000000000000000');
var
  C: PAnsiChar;
  Token: TUnguessableToken;
begin
  for C in kInvalid do EXPECT_FALSE(TUnguessableToken.DeserializeFromString(Z(C), Token), C);
end;

procedure TestVerifySmallerThanOperator;
begin
  TestSmallerThanOperator(Token_(0, 1), Token_(0, 5));
  TestSmallerThanOperator(Token_(1, 0), Token_(5, 0));
  TestSmallerThanOperator(Token_(1, 1), Token_(5, 5));
  TestSmallerThanOperator(Token_(1, 10), Token_(10, 1));
end;

{ as for any two numbers }
procedure TestVerifyHash;
var Token: TUnguessableToken;
begin
  Token := TUnguessableToken.Create_;
  EXPECT_TRUE(HashInts64(Token.GetHighForSerialization, Token.GetLowForSerialization) = Token.Hash);
end;

{ no two are the same }
procedure TestVerifyBasicUniqueness;
var Token: TUnguessableToken;
begin
  EXPECT_TRUE(TUnguessableToken.Create_ <> TUnguessableToken.Create_);
  Token := TUnguessableToken.Create_;
  EXPECT_TRUE(Token.GetHighForSerialization <> Token.GetLowForSerialization);
end;

procedure RegisterTests;
begin
  TEST('UnguessableTokenTest', 'VerifyEveryBit', @TestVerifyEveryBit);
  TEST('UnguessableTokenTest', 'VerifyEqualityOperators', @TestVerifyEqualityOperators);
  TEST('UnguessableTokenTest', 'VerifyConstructors', @TestVerifyConstructors);
  TEST('UnguessableTokenTest', 'VerifySerialization', @TestVerifySerialization);
  TEST('UnguessableTokenTest', 'VerifyToString1', @TestVerifyToString1);
  TEST('UnguessableTokenTest', 'VerifyToString2', @TestVerifyToString2);
  TEST('UnguessableTokenTest', 'VerifyToStringUniqueness', @TestVerifyToStringUniqueness);
  TEST('UnguessableTokenTest', 'VerifyDeserializeZeroes', @TestVerifyDeserializeZeroes);
  TEST('UnguessableTokenTest', 'VerifyDeserializeFromString', @TestVerifyDeserializeFromString);
  TEST('UnguessableTokenTest', 'VerifyDeserializeFromInvalidString', @TestVerifyDeserializeFromInvalidString);
  TEST('UnguessableTokenTest', 'VerifySmallerThanOperator', @TestVerifySmallerThanOperator);
  TEST('UnguessableTokenTest', 'VerifyHash', @TestVerifyHash);
  TEST('UnguessableTokenTest', 'VerifyBasicUniqueness', @TestVerifyBasicUniqueness);
end;

end.
