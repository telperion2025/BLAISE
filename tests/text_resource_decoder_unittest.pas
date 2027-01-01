{ text_resource_decoder_unittest - after Chromium 150's
  third_party/blink/renderer/core/html/parser/text_resource_decoder_test.cc and platform/wtf/text/text_encoding_test.cc.
  Copyright 2014-2025 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: texts that come piece by piece, and guessing what a text is in. UTF8DecodeWithoutBOM is not there because
  no such decoder is, and EncodingForFormSubmission because nothing is sent yet. }
unit text_resource_decoder_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, base.containers.span, blink.text_encoding, blink.text_resource_decoder;

type
  TKind = TResourceContentType;

{ nothing is known about the text but its kind }
function DecoderOf(Kind: TResourceContentType): TTextResourceDecoder;
begin
  Result := TTextResourceDecoder.Create(Kind, TTextEncoding.Create(''));
end;

{ three bytes in front say that it is UTF-8 }
procedure UTF8Decode;
var Decoder: TTextResourceDecoder;
begin
  Decoder := DecoderOf(TKind.kPlainText);
  EXPECT_EQ(UnicodeString('foo'), Decoder.Decode(AsByteSpan(#$ef#$bb#$bf'foo')));
  EXPECT_TRUE(Decoder.Encoding = Utf8Encoding);
end;

{ two bytes in front say which half comes first }
procedure BasicUTF16;
var Decoder: TTextResourceDecoder;
begin
  Decoder := DecoderOf(TKind.kPlainText);
  EXPECT_EQ(UnicodeString('foo'), Decoder.Decode(AsByteSpan(#$ff#$fe'f'#0'o'#0'o'#0)));
  EXPECT_TRUE(Decoder.Encoding = Utf16LittleEndianEncoding);
  Decoder := DecoderOf(TKind.kPlainText);
  EXPECT_EQ(UnicodeString('foo'), Decoder.Decode(AsByteSpan(#$fe#$ff#0'f'#0'o'#0'o')));
  EXPECT_TRUE(Decoder.Encoding = Utf16BigEndianEncoding);
end;

{ half of such a sign is no sign, so these are letters }
procedure BrokenBOMs;

  procedure Check(const Bytes: RawByteString; const Expected: UnicodeString);
  var Decoder: TTextResourceDecoder;
  begin
    Decoder := DecoderOf(TKind.kPlainText);
    EXPECT_EQ(Expected, Decoder.Decode(AsByteSpan(Bytes)));
    EXPECT_TRUE(Decoder.Encoding = Latin1Encoding);
  end;

begin
  Check(#$ef#$bb, WideChar($ef) + WideChar($bb));
  Check(#$ff, WideChar($ff));
  Check(#$fe, WideChar($fe));
end;

{ the first line of XML says it }
procedure XMLDecl;
var Decoder: TTextResourceDecoder;
begin
  Decoder := DecoderOf(TKind.kHTML);
  EXPECT_EQ(UnicodeString('<?xml encoding=''utf-8''?>foo'),
    Decoder.Decode(AsByteSpan('<?xml encoding=''utf-8''?>foo')));
  EXPECT_TRUE(Decoder.Encoding = Utf8Encoding);
end;

{ the first line of a style sheet says it }
procedure CSSCharset;
var Decoder: TTextResourceDecoder;
begin
  Decoder := DecoderOf(TKind.kCSS);
  EXPECT_EQ(UnicodeString('@charset "utf-8";'#10':root{}'),
    Decoder.Decode(AsByteSpan('@charset "utf-8";'#10':root{}')));
  EXPECT_TRUE(Decoder.Encoding = Utf8Encoding);
end;

{ where in the page it was said; it should be within the first 1024 bytes }
procedure MetaCharsetDisposition;

  function Disposition(const Html: RawByteString): TMetaCharsetDisposition;
  var Decoder: TTextResourceDecoder;
  begin
    Decoder := DecoderOf(TKind.kHTML);
    Decoder.Decode(AsByteSpan(Html));
    Result := Decoder.MetaCharsetDisposition;
  end;

begin
  EXPECT_TRUE(Disposition('<!doctype html><html><head><meta charset="utf-8"></head><body>hi</body></html>') =
    TMetaCharsetDisposition.kFoundInFirst1024Bytes);
  EXPECT_TRUE(Disposition('<!doctype html><html><head>' + StringOfChar(AnsiChar(#32), 1100) +
    '<meta charset="utf-8"></head><body>hi</body></html>') = TMetaCharsetDisposition.kFoundAfterFirst1024Bytes);
  EXPECT_TRUE(Disposition('<!doctype html><html><head><title>x</title></head><body>hi</body></html>') =
    TMetaCharsetDisposition.kNotFound);
end;

{ --- text_encoding_test --- }

{ what a form is sent in, which cannot be with 16 bits }
procedure ClosestByteBased;

  procedure Check(const Expected, Name: string);
  begin
    EXPECT_EQ(Expected, TTextEncoding.Create(Name).ClosestByteBasedEquivalent.Name);
  end;

begin
  Check('UTF-8', 'utf-8');
  Check('UTF-8', 'utf-16');
  Check('UTF-8', 'utf-16le');
  Check('UTF-8', 'utf-16be');
  Check('windows-1252', 'windows-1252');
  Check('GBK', 'gbk');
end;

procedure RegisterTests;
begin
  TEST('TextResourceDecoderTest', 'UTF8Decode', UTF8Decode);
  TEST('TextResourceDecoderTest', 'BasicUTF16', BasicUTF16);
  TEST('TextResourceDecoderTest', 'BrokenBOMs', BrokenBOMs);
  TEST('TextResourceDecoderTest', 'XMLDecl', XMLDecl);
  TEST('TextResourceDecoderTest', 'CSSCharset', CSSCharset);
  TEST('TextResourceDecoderTest', 'MetaCharsetDisposition', MetaCharsetDisposition);
  TEST('TextEncoding', 'ClosestByteBased', ClosestByteBased);
end;

end.
