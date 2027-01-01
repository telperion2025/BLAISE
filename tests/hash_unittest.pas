{ hash_unittest - ported from base/hash/hash_unittest.cc, Chromium 150.0.7871.323.
  The names are the original's. Copyright 2014 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: FastHash, as nothing needs that yet. Hash(text) is called
  PersistentHash here, like the one for bytes, which is the same. }
unit hash_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.containers.span, base.hash.hash, blaise.testing;

{ the numbers are the original's, as they are kept in files and must never
  change }
procedure TestDeprecatedHashFromString;
var
  Str: RawByteString;
  I: LongInt;
begin
  EXPECT_EQ(0, PersistentHash(SV('')));
  EXPECT_EQ(2794219650, PersistentHash(SV('hello world')));
  EXPECT_EQ(1006697176, PersistentHash(SV('helmo world')));
  { with a 0 inside }
  EXPECT_EQ(2319902537, PersistentHash(SV('hello'#0' world')));
  EXPECT_EQ(553904462, PersistentHash(SV('hello'#0' worle')));
  { a long one }
  SetLength(Str, 4096);
  for I := 0 to 4095 do Str[I + 1] := AnsiChar((I + 128) and $FF);
  EXPECT_EQ(2797962408, PersistentHash(SV(Str)));
  { the last letter above 127, with 0 to 3 in front of it since the last four }
  Str := 'hello w'#$AB;
  EXPECT_EQ(615571198, PersistentHash(SV(Str)));
  Str := 'hello wo'#$AB;
  EXPECT_EQ(623474296, PersistentHash(SV(Str)));
  Str := 'hello wor'#$AB;
  EXPECT_EQ(4278562408, PersistentHash(SV(Str)));
  Str := 'hello worl'#$AB;
  EXPECT_EQ(3224633008, PersistentHash(SV(Str)));
end;

{ the same for a text that ends with a 0 }
procedure TestDeprecatedHashFromCString;
begin
  EXPECT_EQ(0, PersistentHash(Z('')));
  EXPECT_EQ(2794219650, PersistentHash(Z('hello world')));
end;

{ for each length from 0 to 11, as the last bytes are treated differently }
procedure TestPersistentHashFromSpan;
const
  Str1: RawByteString = 'hello world';
  Str2: RawByteString = #$F0#$F1#$F2#$F3#$F4#$F5#$F6#$F7#$F8#$F9#$FA;
  kHashesByLength1: array[0..11] of LongWord = (
    0, 1213478405, 2371107848, 2412215855, 2296013106, 2963130491, 342812795, 1345887711,
    2394271580, 2806845956, 2484860346, 2794219650);
  kHashesByLength2: array[0..11] of LongWord = (
    0, 2524495555, 901867827, 52332316, 1053305007, 4170027104, 1891345481, 2246421829,
    1241531838, 4191939542, 4100345281, 896950651);
var I: LongInt;
begin
  EXPECT_EQ(0, PersistentHash(ByteSpan(nil, 0)));
  for I := 0 to 11 do
  begin
    EXPECT_EQ(kHashesByLength1[I], PersistentHash(AsByteSpan(Str1).First(I)));
    EXPECT_EQ(kHashesByLength2[I], PersistentHash(AsByteSpan(Str2).First(I)));
  end;
end;

procedure RegisterTests;
begin
  TEST('HashTest', 'DeprecatedHashFromString', @TestDeprecatedHashFromString);
  TEST('HashTest', 'DeprecatedHashFromCString', @TestDeprecatedHashFromCString);
  TEST('HashTest', 'PersistentHashFromSpan', @TestPersistentHashFromSpan);
end;

end.
