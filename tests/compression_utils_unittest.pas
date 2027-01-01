{ compression_utils_unittest - ported from
  third_party/zlib/google/compression_utils_unittest.cc, Chromium
  150.0.7871.323. The names are the original's. Copyright 2014 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit compression_utils_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.containers.span, compression_utils, blaise.testing;

const
  kData: RawByteString = 'hello world';
  { what gzip makes of it, but with 0 for the system }
  kCompressedData: RawByteString = #$1F#$8B#8#0#0#0#0#0#0#0#$CB'H'#$CD#$C9#$C9'W('#$CF'/'#$CA'I'#1#0#$85#$11'J'#$0D#$0B#0#0#0;

{ the same bytes as from the original }
procedure GzipCompression;
var CompressedData: RawByteString;
begin
  CompressedData := '';
  EXPECT_TRUE(GzipCompress(kData, CompressedData));
  EXPECT_EQ(kCompressedData, CompressedData);
end;

procedure GzipUncompression;
var UncompressedData: RawByteString;
begin
  UncompressedData := '';
  EXPECT_TRUE(GzipUncompress(kCompressedData, UncompressedData));
  EXPECT_EQ(kData, UncompressedData);
end;

{ the same from a span instead of a string }
procedure GzipUncompressionFromSpanToString;
var UncompressedData: RawByteString;
begin
  UncompressedData := '';
  EXPECT_TRUE(GzipUncompress(AsByteSpan(kCompressedData), UncompressedData));
  EXPECT_EQ(kData, UncompressedData);
end;

{ larger than the buffers, so it goes through them several times }
procedure LargeInput;
const
  kSize = 32 * 1024;
var
  Data, CompressedData, UncompressedData: RawByteString;
  I: SizeInt;
begin
  Data := '';
  SetLength(Data, kSize);
  for I := 0 to kSize - 1 do Data[I + 1] := AnsiChar(I and $FF);
  CompressedData := '';
  EXPECT_TRUE(GzipCompress(Data, CompressedData));
  UncompressedData := '';
  EXPECT_TRUE(GzipUncompress(CompressedData, UncompressedData));
  EXPECT_EQ(Data, UncompressedData);
end;

{ the same string may be the input and the output }
procedure InPlace;
var Data: RawByteString;
begin
  Data := kData;
  EXPECT_TRUE(GzipCompress(Data, Data));
  EXPECT_EQ(kCompressedData, Data);
  EXPECT_TRUE(GzipUncompress(Data, Data));
  EXPECT_EQ(kData, Data);
end;

procedure RegisterTests;
begin
  TEST('CompressionUtilsTest', 'GzipCompression', @GzipCompression);
  TEST('CompressionUtilsTest', 'GzipUncompression', @GzipUncompression);
  TEST('CompressionUtilsTest', 'GzipUncompressionFromSpanToString', @GzipUncompressionFromSpanToString);
  TEST('CompressionUtilsTest', 'LargeInput', @LargeInput);
  TEST('CompressionUtilsTest', 'InPlace', @InPlace);
end;

end.
