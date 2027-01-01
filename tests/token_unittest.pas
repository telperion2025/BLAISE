{ token_unittest - ported from base/token_unittest.cc, Chromium 150.0.7871.323.
  The names are the original's. Copyright 2018 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit token_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.pickle, base.token, blaise.testing;

{ the two halves of a token }
procedure ExpectToken(High, Low: QWord; const Token: TToken);
begin
  EXPECT_TRUE(High = Token.High);
  EXPECT_TRUE(Low = Token.Low);
  EXPECT_EQ((High or Low) = 0, Token.IsZero);
end;

{ at first it is 0, and a random one never is }
procedure TestConstructors;
var ZeroToken: TToken;
begin
  ExpectToken(0, 0, ZeroToken);
  ExpectToken(1234, 5678, TToken.Create(1234, 5678));
  EXPECT_FALSE(TToken.CreateRandom.IsZero);
end;

procedure TestEquality;
var ZeroToken: TToken;
begin
  EXPECT_TRUE(ZeroToken = TToken.Create(0, 0));
  EXPECT_TRUE(TToken.Create(0, 0) = TToken.Create(0, 0));
  EXPECT_TRUE(TToken.Create(1, 2) = TToken.Create(1, 2));
  EXPECT_TRUE(TToken.Create(1, 2) <> TToken.Create(1, 3));
  EXPECT_TRUE(TToken.Create(1, 2) <> TToken.Create(2, 2));
  EXPECT_TRUE(TToken.Create(1, 2) <> TToken.Create(3, 4));
end;

{ the high half counts first }
procedure TestOrdering;
begin
  EXPECT_TRUE(TToken.Create(0, 0) < TToken.Create(0, 1));
  EXPECT_TRUE(TToken.Create(0, 1) < TToken.Create(0, 2));
  EXPECT_TRUE(TToken.Create(0, 1) < TToken.Create(1, 0));
  EXPECT_TRUE(TToken.Create(0, 2) < TToken.Create(1, 0));
end;

{ 32 digits, the high half first }
procedure TestToString;
begin
  EXPECT_EQ(SV('00000000000000000000000000000000'), TToken.Create(0, 0).ToString);
  EXPECT_EQ(SV('00000000000000010000000000000002'), TToken.Create(1, 2).ToString);
  EXPECT_EQ(SV('0123456789ABCDEF5A5A5A5AA5A5A5A5'), TToken.Create($0123456789ABCDEF, $5A5A5A5AA5A5A5A5).ToString);
  EXPECT_EQ(SV('FFFFFFFFFFFFFFFDFFFFFFFFFFFFFFFE'),
    TToken.Create(QWord($FFFFFFFFFFFFFFFD), QWord($FFFFFFFFFFFFFFFE)).ToString);
end;

{ exactly 32 of them, neither more nor less }
procedure TestFromString;
var
  Digits: RawByteString;
  Token: TToken;

  function Read_(Len: SizeInt): Boolean;
  begin
    Result := TToken.FromString(SV(Digits).Substr(0, Len), Token);
  end;

begin
  Digits := '3141592653589793238462643383279502884197';
  EXPECT_TRUE(Read_(32));
  EXPECT_TRUE(Token = TToken.Create($3141592653589793, $2384626433832795));
  EXPECT_FALSE(Read_(0));
  EXPECT_FALSE(Read_(1));
  EXPECT_FALSE(Read_(16));
  EXPECT_FALSE(Read_(31));
  EXPECT_TRUE(Read_(32));
  EXPECT_FALSE(Read_(33));
  { capitals only }
  Digits[6] := 'a';
  EXPECT_FALSE(Read_(32));
  Digits[6] := 'A';
  EXPECT_TRUE(Read_(32));
end;

{ written to a pickle and read again }
procedure TestPickle_;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Token: TToken;
begin
  Pickle := TPickle.Create;
  WriteTokenToPickle(Pickle, TToken.Create(1234, 5678));
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(ReadTokenFromPickle(Iter, Token));
  ExpectToken(1234, 5678, Token);
  Pickle.Free;
end;

procedure RegisterTests;
begin
  TEST('TokenTest', 'Constructors', @TestConstructors);
  TEST('TokenTest', 'Equality', @TestEquality);
  TEST('TokenTest', 'Ordering', @TestOrdering);
  TEST('TokenTest', 'ToString', @TestToString);
  TEST('TokenTest', 'FromString', @TestFromString);
  TEST('TokenTest', 'Pickle', @TestPickle_);
end;

end.
