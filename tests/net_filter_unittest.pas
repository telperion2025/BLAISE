{ net_filter_unittest - content packed with gzip, deflate, br and zstd.
  After net/filter/gzip_source_stream_unittest.cc, brotli_source_stream_unittest.cc,
  zstd_source_stream_unittest.cc and filter_source_stream_unittest.cc, Chromium
  150.0.7871.323. Copyright 2016 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. The files of ZstdTest are from
  tests/golden-decompression and golden-decompression-errors of Zstandard, commit
  5233c58e: copyright (c) Meta Platforms, Inc. and affiliates, licences/zstd.txt.

  What is packed here was packed by the programs of their makers, and not by ours. }
unit net_filter_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.base64, base.strings.string_view, zstd.decompress, net.net_errors, net.http_response_headers,
  net.filter_source_stream, blaise.testing;

const
  kText = 'Hello, hello, hello world. ';
  { three times kText }
  kGzip = 'H4sIAAAAAAAC//NIzcnJ11HIQKIUyvOLclL0FDzIkgIAeKrnW1EAAAA=';
  kZlib = 'eJzzSM3JyddRyECiFMrzi3JS9BQ8yJICAHw9G98=';
  kRaw = '80jNycnXUchAohTK84tyUvQUPMiSAgA=';
  kBrotli = 'G1AAYByHcSyxxtLsUg3CglQm0JLN5a0fWKQYfCQm8dpmScBWN9AN';
  kZstd = 'KLUv/SBR9QAAiEhlbGxvLCBoIHdvcmxkLiBIBAB8EgAO3IxHceEC';
  { the lines 1*1=1 to 700*0=0, with a checksum }
  kNumbers = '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';

function Unpack64(const Text: RawByteString): RawByteString;
begin
  Base64Decode(SV(Text), Result, TBase64DecodePolicy.kStrict);
end;

{ in pieces of Step bytes; '!' and the error if there is one }
function Decode(const Types: TSourceStreamTypes; const Input: RawByteString; Step: LongInt): RawByteString;
var
  Decoder: TContentDecoder;
  At, Part, Error: LongInt;
begin
  Result := '';
  Decoder := TContentDecoder.Create(Types);
  At := 0;
  while At < Length(Input) do
  begin
    Part := Length(Input) - At;
    if Part > Step then
      Part := Step;
    Error := Decoder.Decode(PByte(PAnsiChar(Input)) + At, Part, Result);
    if Error <> OK then
    begin
      Result := '!' + ErrorToShortString(Error);
      Break;
    end;
    Inc(At, Part);
  end;
  Decoder.Free;
end;

procedure EachKind;
const
  kSteps: array[0..3] of LongInt = (1, 2, 7, 1000);
var
  Step: LongInt;
begin
  for Step in kSteps do
  begin
    EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstGzip), Unpack64(kGzip), Step));
    EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstDeflate), Unpack64(kZlib), Step));
    { without the header that belongs there, which some servers forget }
    EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstDeflate), Unpack64(kRaw), Step));
    EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstBrotli), Unpack64(kBrotli), Step));
    EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstZstd), Unpack64(kZstd), Step));
  end;
  EXPECT_EQ('as it is', Decode(nil, 'as it is', 3));
end;

{ no error, but what has come }
procedure EndsTooEarly;

  function Half(Kind: TSourceStreamType; const Text: RawByteString): RawByteString;
  var
    Input: RawByteString;
  begin
    Input := Unpack64(Text);
    Result := Decode(TSourceStreamTypes.Create(Kind), Copy(Input, 1, Length(Input) - 12), 1000);
  end;

begin
  EXPECT_EQ('Hello, hello', Copy(Half(sstGzip, kGzip), 1, 12));
  EXPECT_EQ('', Half(sstZstd, kZstd));
  EXPECT_TRUE(Copy(Half(sstBrotli, kBrotli), 1, 1) <> '!');
end;

procedure MoreBehindTheEnd;
begin
  EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstGzip), Unpack64(kGzip) + 'something', 9));
  EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstBrotli), Unpack64(kBrotli) + 'something', 9));
  { several of them count as one }
  EXPECT_EQ(kText + kText + kText + kText + kText + kText,
    Decode(TSourceStreamTypes.Create(sstZstd), Unpack64(kZstd) + Unpack64(kZstd), 9));
end;

procedure Damaged;
var
  Input: RawByteString;
begin
  EXPECT_EQ('!ERR_CONTENT_DECODING_FAILED', Decode(TSourceStreamTypes.Create(sstGzip), 'no gzip at all', 100));
  EXPECT_EQ('!ERR_CONTENT_DECODING_FAILED', Decode(TSourceStreamTypes.Create(sstBrotli), #$FF#$FF#$FF#$FF, 100));
  EXPECT_EQ('!ERR_CONTENT_DECODING_FAILED', Decode(TSourceStreamTypes.Create(sstZstd), 'no zstd at all', 100));
  { nobody looks at the checksum of gzip }
  Input := Unpack64(kGzip);
  Input[Length(Input) - 6] := 'x';
  EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstGzip), Input, 100));
end;

procedure SeveralTimes;
var
  Headers: THttpResponseHeaders;
  Types: TSourceStreamTypes;
begin
  Headers := THttpResponseHeaders.FromText('HTTP/1.1 200 OK'#10'Content-Encoding: gzip, BR'#10'Content-Encoding: zstd'#10);
  Types := GetContentEncodingTypes(Headers);
  EXPECT_EQ(3, Length(Types));
  EXPECT_TRUE((Types[0] = sstGzip) and (Types[1] = sstBrotli) and (Types[2] = sstZstd));
  { zstd of zstd: a frame with one block that is as it is }
  EXPECT_EQ(kText + kText + kText, Decode(TSourceStreamTypes.Create(sstBrotli, sstZstd),
    #$28#$B5#$2F#$FD#$20#$27#$39#$01#$00 + Unpack64(kBrotli), 5));
  Headers := THttpResponseHeaders.FromText('HTTP/1.1 200 OK'#10'Content-Encoding: gzip, unheard-of'#10);
  EXPECT_EQ(0, Length(GetContentEncodingTypes(Headers)));
  EXPECT_EQ(0, Length(GetContentEncodingTypes(THttpResponseHeaders.FromText('HTTP/1.1 200 OK'#10))));
end;

{ --- Zstandard alone --- }

procedure Golden;

  procedure Check(const Text: RawByteString; IsGood: Boolean; const Expected: RawByteString);
  var
    Output: RawByteString;
  begin
    EXPECT_EQ(IsGood, ZstdDecompress(Unpack64(Text), Output), string(Text));
    if IsGood then
      EXPECT_TRUE(Output = Expected, string(Text));
  end;

begin
  { rle-first-block, empty-block, zeroSeq_2B }
  Check('KLUv/aQAABAAAgAQAAIAEAACABAAAgAQAAIAEAACABAAAgAQAAMAEADxPhbh', True, StringOfChar(#0, 1048576));
  Check('KLUv/QAAFQAAAAA=', True, '');
  Check('KLUv/QAAhQAAaEhlbGxvIFdvcmxkIQqAAA==', True, 'Hello World!'#10);
  { off0.bin, truncated_huff_state, zeroSeq_extraneous }
  Check('KLUv/QAARQAACAACAC9DC64=', False, '');
  Check('KLUv/QAAVQAAcoABBCB+HwKqAA==', False, '');
  Check('KLUv/QAAlQAAaEhlbGxvIFdvcmxkIQqAAAAA', False, '');
end;

{ with everything that the format has: codes of both kinds, four rows of literals, repeated distances, a checksum }
procedure Numbers;
var
  Expected, Input, Output: RawByteString;
  I, J: LongInt;
begin
  Expected := '';
  for I := 1 to 700 do
    Expected := Expected + RawByteString(Format('%d*%d=%d'#10, [I, I mod 7, I * (I mod 7)]));
  Input := Unpack64(kNumbers);
  EXPECT_TRUE(ZstdDecompress(Input, Output) and (Output = Expected));
  { Whatever is wrong is noticed, if by nothing else then by the checksum, and nothing worse happens }
  for I := 5 to Length(Input) do
    for J := 0 to 7 do
    begin
      { all bits where the tables are, and after that one of each byte }
      if (I > 100) and (J <> I mod 8) then
        Continue;
      Input[I] := AnsiChar(Ord(Input[I]) xor (1 shl J));
      if ZstdDecompress(Input, Output) and (Output <> Expected) then
        EXPECT_TRUE(False, Format('byte %d, bit %d', [I, J]));
      Input[I] := AnsiChar(Ord(Input[I]) xor (1 shl J));
    end;
  for I := 0 to Length(Input) - 1 do
    if ZstdDecompress(Copy(Input, 1, I), Output) and (I > 0) then
      EXPECT_TRUE(False, Format('only %d bytes', [I]));
end;

procedure Skipped;
var
  Output: RawByteString;
  Decoder: TZstdDecoder;
  Input: RawByteString;
begin
  { a frame with something for others }
  EXPECT_TRUE(ZstdDecompress(#$53#$2A#$4D#$18#3#0#0#0'abc' + Unpack64(kZstd), Output));
  EXPECT_EQ(kText + kText + kText, Output);
  { a window of 16 MB is too much for a browser }
  Input := #$28#$B5#$2F#$FD#$00#$70#$01#$00#$00;
  Decoder := TZstdDecoder.Create;
  EXPECT_FALSE(Decoder.Write(PByte(PAnsiChar(Input)), Length(Input), Output));
  EXPECT_TRUE(Decoder.Error = TZstdError.kWindowTooLarge);
  Decoder.Free;
end;

procedure RegisterTests;
begin
  TEST('SourceStreamTest', 'EachKind', @EachKind);
  TEST('SourceStreamTest', 'EndsTooEarly', @EndsTooEarly);
  TEST('SourceStreamTest', 'MoreBehindTheEnd', @MoreBehindTheEnd);
  TEST('SourceStreamTest', 'Damaged', @Damaged);
  TEST('SourceStreamTest', 'SeveralTimes', @SeveralTimes);
  TEST('ZstdTest', 'Golden', @Golden);
  TEST('ZstdTest', 'Numbers', @Numbers);
  TEST('ZstdTest', 'Skipped', @Skipped);
end;

end.
