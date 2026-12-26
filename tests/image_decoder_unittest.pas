{ image_decoder_unittest - the sizes of pictures. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit image_decoder_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, blaise.testing, blink.image_decoder, blink.image_resource;

function Bytes(const Text: RawByteString): TBytes;
begin
  SetLength(Result, Length(Text));
  Move(Text[1], Result[0], Length(Text));
end;

function SizeOf_(const Text: RawByteString): string;
var
  Info: TImageInfo;
begin
  if ReadImageInfo(Bytes(Text), Info) then
    Result := IntToStr(Info.Width) + 'x' + IntToStr(Info.Height)
  else
    Result := 'none';
end;

procedure Sizes;
const
  kPng = #137'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#0#1#44#0#0#0#5;
  kExif = 'Exif'#0#0'II*'#0#8#0#0#0#1#0#$12#1#3#0#1#0#0#0#6#0#0#0#0#0#0#0;
  kFrame = #255#$C0#0#17#8#0#20#0#30#3#1#17#0#2#17#1#3#17#1;
begin
  EXPECT_EQ('300x5', SizeOf_(kPng));
  EXPECT_EQ('30x20', SizeOf_(#255#216 + kFrame));
  { it lies on its side }
  EXPECT_EQ('20x30', SizeOf_(#255#216#255#$E1#0 + AnsiChar(Length(kExif) + 2) + kExif + kFrame));
  EXPECT_EQ('258x3', SizeOf_('GIF89a'#2#1#3#0));
  EXPECT_EQ('16x9', SizeOf_('RIFF'#0#0#0#0'WEBPVP8 '#0#0#0#0#0#0#0#$9D#1#$2A#16#0#9#0));
  EXPECT_EQ('2x5', SizeOf_('RIFF'#0#0#0#0'WEBPVP8L'#0#0#0#0#$2F#1#0#1#0));
  { its first line is the upper one }
  EXPECT_EQ('7x4', SizeOf_('BM'#0#0#0#0#0#0#0#0#54#0#0#0#40#0#0#0#7#0#0#0#$FC#$FF#$FF#$FF));
  EXPECT_EQ('256x256', SizeOf_(#0#0#1#0#2#0#16#16 + StringOfChar(AnsiChar(#0), 14) + #0#0 +
    StringOfChar(AnsiChar(#0), 14)));
end;

procedure Broken;
begin
  EXPECT_EQ('none', SizeOf_('nothing'));
  EXPECT_EQ('none', SizeOf_(#137'PNG'#13#10#26#10));
  EXPECT_EQ('none', SizeOf_('GIF89a'));
  EXPECT_EQ('none', SizeOf_(#255#216#255#$E1#255));
end;

function Natural(const Text: RawByteString): string;
var
  Sizing: TNaturalSizing;
  Image: TImageResource;
begin
  Image := TImageResource.Create(Bytes(Text));
  if Image.IsBroken then
    Exit('none');
  Sizing := Image.Sizing;
  Result := '';
  if Sizing.HasWidth then
    Result := IntToStr(Round(Sizing.Width));
  Result := Result + 'x';
  if Sizing.HasHeight then
    Result := Result + IntToStr(Round(Sizing.Height));
  Result := Result + ' ' + IntToStr(Round(Sizing.RatioWidth)) + ':' + IntToStr(Round(Sizing.RatioHeight));
end;

procedure Svg;
begin
  EXPECT_EQ('30x96 30:96', Natural('<?xml version="1.0"?><svg xmlns="http://www.w3.org/2000/svg" width="30px" ' +
    'height="1in" viewBox="0 0 1 1"/>'));
  EXPECT_EQ('30x 4:3', Natural('<svg width="30" height="50%" viewBox="0 0 4 3"></svg>'));
  EXPECT_EQ('x 0:0', Natural('<svg></svg>'));
  EXPECT_EQ('none', Natural('<html></html>'));
end;

procedure RegisterTests;
begin
  TEST('ImageDecoder', 'Sizes', Sizes);
  TEST('ImageDecoder', 'Broken', Broken);
  TEST('ImageDecoder', 'Svg', Svg);
end;

end.
