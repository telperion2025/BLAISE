{ image_decoder_unittest - the sizes of pictures, and their pixels.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit image_decoder_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, Math, base.base64, base.strings.string_view, blaise.testing,
  blink.image_decoder, blink.image_resource, skia.color, skia.pixmap, zlib.zutil;

{ the tests write pictures as text }
function Bytes(const Text: RawByteString): TBytes;
begin
  SetLength(Result, Length(Text));
  Move(Text[1], Result[0], Length(Text));
end;

{ width and height, or none if it is no picture }
function SizeOf_(const Text: RawByteString): string;
var
  Info: TImageInfo;
begin
  if ReadImageInfo(Bytes(Text), Info) then
    Result := IntToStr(Info.Width) + 'x' + IntToStr(Info.Height)
  else
    Result := 'none';
end;

{ only the first bytes of a file are needed for this }
procedure Sizes;
const
  { PNG has the size in its first part }
  kPng = #137'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#0#1','#0#0#0#5#8#6#0#0#0#255#169#209'?'#0#0#0#0'IDAT5'#175#6#30;
  { a note of a camera that the picture must be turned }
  kExif = 'Exif'#0#0'II*'#0#8#0#0#0#1#0#$12#1#3#0#1#0#0#0#6#0#0#0#0#0#0#0;
  { and the header of a scan: only then it is known to be one }
  kFrame = #255#$C0#0#17#8#0#20#0#30#3#1#17#0#2#17#1#3#17#1#255#$DA#0#12#3#1#0#2#0#3#0#0'?'#0;
begin
  EXPECT_EQ('300x5', SizeOf_(kPng));
  EXPECT_EQ('30x20', SizeOf_(#255#216 + kFrame));
  { it lies on its side }
  EXPECT_EQ('20x30', SizeOf_(#255#216#255#$E1#0 + AnsiChar(Length(kExif) + 2) + kExif + kFrame));
  { GIF }
  EXPECT_EQ('258x3', SizeOf_('GIF89a'#2#1#3#0#0#0#0','#0#0#0#0#1#0#1#0));
  { WebP with loss }
  EXPECT_EQ('16x9', SizeOf_('RIFF'#22#0#0#0'WEBPVP8 '#10#0#0#0#$10#0#0#$9D#1#$2A#16#0#9#0));
  { WebP without loss }
  EXPECT_EQ('2x5', SizeOf_('RIFF'#18#0#0#0'WEBPVP8L'#5#0#0#0#$2F#1#0#1#0#0));
  { its first line is the upper one }
  EXPECT_EQ('7x4', SizeOf_('BM'#0#0#0#0#0#0#0#0#54#0#0#0#40#0#0#0#7#0#0#0#$FC#$FF#$FF#$FF#1#0#24 +
    StringOfChar(AnsiChar(#0), 25)));
  { an icon with two sizes, of which the larger counts }
  EXPECT_EQ('256x256', SizeOf_(#0#0#1#0#2#0#16#16 + StringOfChar(AnsiChar(#0), 10) + #38#0#0#0#0#0 +
    StringOfChar(AnsiChar(#0), 10) + #38#0#0#0));
end;

{ not a picture, or not enough of one }
procedure Broken;
begin
  EXPECT_EQ('none', SizeOf_('nothing'));
  EXPECT_EQ('none', SizeOf_(#137'PNG'#13#10#26#10));
  EXPECT_EQ('none', SizeOf_('GIF89a'));
  EXPECT_EQ('none', SizeOf_(#255#216#255#$E1#255));
  { too large }
  EXPECT_EQ('none', SizeOf_(#137'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#0#128#0#0#1#0#0#8#6#0#0#0#128#192'I'#19 +
    #0#0#0#0'IDAT5'#175#6#30));
end;

{ the colours of all pixels, multiplied by alpha }
function PixelsOf(const Text: RawByteString): string;
var
  Info: TImageInfo;
  Bitmap: TSkBitmap;
  X, Y: LongInt;
begin
  Result := 'none';
  if not ReadImageInfo(Bytes(Text), Info) or
    not DecodeImage(Bytes(Text), Info, Info.Width, Info.Height, Bitmap) then
    Exit;
  Result := '';
  for Y := 0 to Bitmap.Pixmap.Height - 1 do
    for X := 0 to Bitmap.Pixmap.Width - 1 do
      Result := Result + ' ' + IntToHex(Bitmap.Pixmap.Addr32(X, Y)^, 8);
  Delete(Result, 1, 1);
end;

{ PNG in several ways to write the pixels }
procedure Png;
const
  kStart = #137'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#0#0;
  kEnd = #0#0#0#0'IEND'#174'B`'#130;
  { each line is written in another way }
  kFilters = kStart + #3#0#0#0#5#8#6#0#0#0#128'qV'#162#0#0#0'IIDATx'#218#5#193'1'#1#128'0'#12#4#192#15' '#161'"' +
    #222#1#149#241'8'#192#10'['#7'Dd'#237#132#141#172'L'#196'M'#184'3'#10#225#137#222#189#180'd'#214'>H'#232'4'#172 +
    'j'#243'E'#203#15'w]['#194#145#207'0'#225'(0'#162#20'AJ'#248#1'@'#223#25#237'i'#163'z'#21 + kEnd;
  { two bits for a pixel, in seven passes }
  kPalette = kStart + #5#0#0#0#3#2#3#0#0#1'Q_'#29#253#0#0#0#12'PLTE'#255#0#0#0#255#0#1#2#3#10#20#30'_'#164#0#222 +
    #0#0#0#3'tRNS'#255#128#0#127'mhx'#0#0#0#20'IDATx'#218'c`'#0#130#6#6#5#134#2' '#220#216#0#0#12'Q'#2#178#240'||' +
    #193 + kEnd;
  { 16 bits for a pixel. One grey is not there }
  kGray = kStart + #3#0#0#0#2#16#0#0#0#0#232#143#229#133#0#0#0#2'tRNS@'#0#134#234#130'='#0#0#0#22'IDATx'#218'c``h' +
    #248#255#255'?'#131#144#137#3#3#195#127#0'#'#226#5#3#214'm'#244#183 + kEnd;
begin
  { pixels that are half transparent have darker numbers, as they are
    multiplied }
  EXPECT_EQ('C81F3F00 00000000 50003F50 FF0028FF 00000000 50190D00 50190D0D FF505000 280D1F28 500D0D3F 00000000 ' +
    'FF50FF50 FF28C8C8 280D1F1F 00000000', PixelsOf(kFilters));
  EXPECT_EQ('FFFF0000 80008000 00000000 FF0A141E FFFF0000 00000000 FF0A141E FFFF0000 80008000 00000000 FFFF0000 ' +
    '80008000 00000000 FF0A141E FFFF0000', PixelsOf(kPalette));
  EXPECT_EQ('FF000000 FF808080 FFFFFFFF FF121212 00000000 FF000000', PixelsOf(kGray));
end;

{ GIF with its lines in another order }
procedure Gif;
begin
  { in four passes, and not as wide as the picture }
  EXPECT_EQ('00000000 FFFF0000 FFFF0000 FFFF0000 FFFF0000 FFFF0000 00000000 FF00FF00 FF0000FF 00000000 FFFF0000 ' +
    'FF00FF00 00000000 FF0000FF FF0000FF FF0000FF FF0000FF FF0000FF 00000000 00000000 FFFF0000 FF00FF00 FF0000FF ' +
    '00000000 00000000 FF00FF00 FF00FF00 FF00FF00 FF00FF00 FF00FF00',
    PixelsOf('GIF89a'#6#0#5#0#129#0#0#255#0#0#0#255#0#0#0#255#9#9#9'!'#249#4#1#0#0#3#0','#1#0#0#0#5#0#5#0'@'#2#10 +
    #132#29#153#194#28'2@'#136'o'#20#0';'));
end;

{ BMP with a palette }
procedure Bmp;
begin
  { four bits for a pixel, with runs, the lowest line first }
  EXPECT_EQ('FF0000FF FF00FF00 FFFF0000 FFFF0000 FF00FF00 FFFF0000', PixelsOf('BM'#0#0#0#0#0#0#0#0'B'#0#0#0'('#0#0#0 +
    #3#0#0#0#2#0#0#0#1#0#4#0#2#0#0#0#0#0#0#0#0#0#0#0#0#0#0#0#3#0#0#0#0#0#0#0#0#0#255#0#0#255#0#0#255#0#0#0#3#1#0#0 +
    #0#3'!'#0#0#1));
end;

{ the first 8 pixels of a line, of a picture that is made in the size Width by Height }
function LineOf(const Data: TBytes; Width, Height, Line: LongInt): string;
var
  Info: TImageInfo;
  Bitmap: TSkBitmap;
  X: LongInt;
begin
  Result := 'none';
  if not ReadImageInfo(Data, Info) or not DecodeImage(Data, Info, Width, Height, Bitmap) then
    Exit;
  Result := '';
  for X := 0 to Min(Bitmap.Pixmap.Width, 8) - 1 do
    Result := Result + ' ' + IntToHex(Bitmap.Pixmap.Addr32(X, Line)^, 8);
  Delete(Result, 1, 1);
end;

{ JPEG, whose pixels must be exactly those of Chromium }
procedure Jpeg;
const
  { of 16 by 32, with a quarter as many colours. It has no tables of codes, and a marker after half of it }
  kSequential =
    '/9j/2wBDABQODxIPDRQSEBIXFRQYHjIhHhwcHj0sLiQySUBMS0dARkVQWnNiUFVtVkVGZIhlbXd7gYKBTmCNl4x9lnN+gXz/2wBDARUXFx4aHjsh' +
    'ITt8U0ZTfHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHz/wAARCAAgABADASIAAhEBAxEB/90ABAAB/9oA' +
    'DAMBAAIRAxEAPwDmYIc44rShtwBk8UlrEAMmr8MX8TcnsK0SioptXZ1YSqf/0K9vF8ij1rQhj6H8vpTII/lHHatCGL29qydT3V/X9dTmwlU//9k=';
  { the same in several scans }
  kProgressive =
    '/9j/2wBDABQODxIPDRQSEBIXFRQYHjIhHhwcHj0sLiQySUBMS0dARkVQWnNiUFVtVkVGZIhlbXd7gYKBTmCNl4x9lnN+gXz/2wBDARUXFx4aHjsh' +
    'ITt8U0ZTfHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHx8fHz/wgARCAAgABADASIAAhEBAxEB/8QAFwABAQEB' +
    'AAAAAAAAAAAAAAAABAECBf/EABYBAQEBAAAAAAAAAAAAAAAAAAMCBP/aAAwDAQACEAMQAAAB5iYiliMoLL//xAAWEAEBAQAAAAAAAAAAAAAAAAAB' +
    'AAL/2gAIAQEAAQUCCM2SCyQQQX//xAAWEQADAAAAAAAAAAAAAAAAAAAAAgP/2gAIAQMBAT8BkxJj/8QAFxEAAwEAAAAAAAAAAAAAAAAAABEhEv/a' +
    'AAgBAgEBPwGI1D//xAAUEAEAAAAAAAAAAAAAAAAAAAAw/9oACAEBAAY/Ag//xAAYEAADAQEAAAAAAAAAAAAAAAABECEAQf/aAAgBAQABPyF9djoB' +
    'Ulf/2gAMAwEAAgADAAAAECD/AP/EABQRAQAAAAAAAAAAAAAAAAAAABD/2gAIAQMBAT8QP//EABkRAQACAwAAAAAAAAAAAAAAAAEA8BEhQf/aAAgB' +
    'AgEBPxAAFMsdFvZ//8QAHRAAAgICAwEAAAAAAAAAAAAAAAERIUFhMVFxkf/aAAgBAQABPxCaKEJS6EpSzaPCKbs4H88KlYNOj//Z';
  kLine0 = 'FF03000B FF0A000F FF150417 FF1F0417 FF280114 FF36020E FF470604 FF580900';
  kLine17 = 'FF006736 FF0B713F FF207E4A FF31836C FF407C9E FF4A77A0 FF557778 FF5F7171';
  kHalf3 = 'FF093200 FF213126 FF3D276F FF61249D FF8C29AA FFAE2DA4 FFC42AA2 FFC9209F';
  kSmall3 = 'FF0A3D12 FF2E3D68 FF6340A8 FF8F3F94 FFA5345F FFCE4966';
  { what was not read stays transparent }
  kNothing = '00000000 00000000 00000000 00000000 00000000 00000000 00000000 00000000';
  { so many bytes are the first half of it }
  kSecondHalf = 214;
var
  Sequential, Progressive: TBytes;
begin
  { both files have the same picture }
  EXPECT_TRUE(Base64Decode(SV(kSequential), Sequential));
  EXPECT_TRUE(Base64Decode(SV(kProgressive), Progressive));
  EXPECT_EQ(kLine0, LineOf(Sequential, 16, 32, 0));
  EXPECT_EQ(kLine17, LineOf(Sequential, 16, 32, 17));
  EXPECT_EQ(kLine0, LineOf(Progressive, 16, 32, 0));
  EXPECT_EQ(kLine17, LineOf(Progressive, 16, 32, 17));
  { smaller at once, by eighths }
  EXPECT_EQ(kHalf3, LineOf(Sequential, 8, 16, 3));
  EXPECT_EQ(kSmall3, LineOf(Progressive, 6, 12, 3));
  { not a size that can be made this way }
  EXPECT_EQ('none', LineOf(Sequential, 8, 15, 3));
  { the last two lines that are there need the next ones }
  Sequential := Copy(Sequential, 0, kSecondHalf);
  EXPECT_EQ(kLine0, LineOf(Sequential, 16, 32, 0));
  EXPECT_FALSE(LineOf(Sequential, 16, 32, 13) = kNothing);
  EXPECT_EQ(kNothing, LineOf(Sequential, 16, 32, 14));
end;

{ the size that a picture asks for, and its proportions }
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

{ SVG: a unit, a percentage, or nothing at all }
procedure Svg;
begin
  EXPECT_EQ('30x96 30:96', Natural('<?xml version="1.0"?><svg xmlns="http://www.w3.org/2000/svg" width="30px" ' +
    'height="1in" viewBox="0 0 1 1"/>'));
  EXPECT_EQ('30x 4:3', Natural('<svg xmlns="http://www.w3.org/2000/svg" width="30" height="50%" viewBox="0 0 4 3"/>'));
  EXPECT_EQ('x 0:0', Natural('<svg xmlns="http://www.w3.org/2000/svg"></svg>'));
  { without the namespace it is an element of no kind }
  EXPECT_EQ('none', Natural('<svg width="30" height="50"></svg>'));
  EXPECT_EQ('none', Natural('<html></html>'));
end;

{ WebP in its three forms }
procedure Webp;
const
  { of 3 by 5, with alpha }
  kLossy =
    'UklGRnIAAABXRUJQVlA4WAoAAAAQAAAAAgAABAAAQUxQSBAAAAAAf42bf42bf42af4yZf4uXVlA4IDwAAADwAQCdASoDAAUAAkA4JbACdLoAAwhA' +
    'W5AA/rdHo3uDQ3Oxw3rv//a0bc/6t2X/Vofw4ftk4DTciIesgAA=';
  { the same without loss }
  kLossless =
    'UklGRnoAAABXRUJQVlA4TG0AAAAvAgABEHegqJEkZcm/oRW0bzhGG4oaSVKy+1r//tYAHDNGQds2TC9/xOuUBACCIFUy37kHXQeEioIa+1z+vbNN' +
    'AIKX00sTlz8D3gdIhDc0G6t8nKYOoRCSJOdyBDiP4zj/qjd4pIj+x8Ha76dTAA==';
  { of 16 by 16, without alpha }
  kOpaque =
    'UklGRpIAAABXRUJQVlA4IIYAAACQAgCdASoQABAAAkA4JbACdLoAfiIDU/17I2ceUAD2R/NTXtoz5HtvBChh/N0AdMp0nH43xzmgQrbH3+8R/6Rp' +
    'rvMkJpvt3xVHUvx2ey3wpkOjDgiNz9lsq/+x3UOuxKMun//Xf2/599q385CyRkfrTJdp0yOB/dhfIoE7YhBGt+RT71EAAA==';
  kLossy3 = '7F5E4F00 8C4D3E00 997C6C09';
  kLossless3 = '7F635201 8C4D4103 99866B00';
  kOpaque9 = 'FFD1AF00 FFCEAA00 FFCBA200 FFC49D04 FFB79A0E FF7F6D00 FF110C00 FF1F1700';
var
  Bytes: TBytes;
begin
  EXPECT_TRUE(Base64Decode(SV(kLossy), Bytes));
  EXPECT_EQ(kLossy3, LineOf(Bytes, 3, 5, 3));
  { one that breaks off is broken }
  EXPECT_EQ('none', LineOf(Copy(Bytes, 0, Length(Bytes) - 1), 3, 5, 3));
  EXPECT_TRUE(Base64Decode(SV(kLossless), Bytes));
  EXPECT_EQ(kLossless3, LineOf(Bytes, 3, 5, 3));
  EXPECT_TRUE(Base64Decode(SV(kOpaque), Bytes));
  EXPECT_EQ(kOpaque9, LineOf(Bytes, 16, 16, 9));
end;

{ Pictures that move, of 5 by 4 pixels and with 5 frames each, in which a frame may be put over the last one, take its
  place, or go back to the one before it. What each looks like is what the ImageDecoder of Chromium 150 says: the
  numbers are check sums of the pixels as text. }
procedure Moving;
const
  kGif = 'R0lGODlhBQAEAIIAAAAAAP8AAP//AAAA/wD/AAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwECAAAh+QQFBQAAACwAAAAABQAEAAAI' +
    'EQADAAAgYCCBgQIBDEA4sGBAACH5BAkMAAAALAAAAAAFAAQAggAAAAD/AP//AAAA//8AAAAAAAAAAAAAAAgRAAEAECAwgEACAgcU' +
    'FEgQQEAAIfkEDQAAAAAsAAAAAAUABACCAAAAAAD///8AAP8A/wAAAAAAAAAAAAAACBIAAQgAACAAQQIEDQIYQHBgwYAAIfkECR4A' +
    'AAAsAAAAAAUABACCAAAA//8AAAD/AP8A/wAAAAAAAAAAAAAACBEAAwAAIGAggYECAQxAOLBgQAAh+QQFBwAAACwAAAAABQAEAIIA' +
    'AAAAAP//AAAA/wD//wAAAAAAAAAAAAAIEQABAAggUIBAAgIHFBRIEEBAADs=';
  kPng = 'iVBORw0KGgoAAAANSUhEUgAAAAUAAAAECAYAAABGM/VAAAAACGFjVEwAAAAFAAAAA9ikHtoAAAAaZmNUTAAAAAAAAAAFAAAABAAA' +
    'AAAAAAAAAAEAFAAAligNwwAAACRJREFUeJxj+M/A8J8BCv7/R7AZGJA4yIoYGBj+NzBgk4FpBwCh3Q9yoNXkegAAABpmY1RMAAAA' +
    'AQAAAAUAAAAEAAAAAAAAAAAAAwAZAQERXybzAAAAJWZkQVQAAAACeJxjYICC//8Z/jPAwX+GBgQTwYaoQ8j8RxaGcwASkwz1j5pO' +
    'AgAAABpmY1RMAAAAAwAAAAUAAAAEAAAAAAAAAAAAAQDIAgEhb6q+AAAAKGZkQVQAAAAEeJxVyzEOACAMw8B7Oj93NyiZLFsB5bjr' +
    'cWSVVmnr7z42hw31GscMkQAAABpmY1RMAAAABQAAAAUAAAAEAAAAAAAAAAAAAwAKAABhf5ueAAAAJ2ZkQVQAAAAGeJxj+P+f4T8D' +
    'HPxHsP8zICTQFDE0MOCQ+c/AwMAAAOSaEHH1Wp0VAAAAGmZjVEwAAAAHAAAABQAAAAQAAAAAAAAAAAAHAGQBAVU8CUoAAAAkZmRB' +
    'VAAAAAh4nGNggIP//xFMBoYGJOEGJEUM/5EUIXQgawcA7akL9oUVDRwAAAAASUVORK5CYII=';
  kWebp = 'UklGRrwBAABXRUJQVlA4WAoAAAASAAAABAAAAwAAQU5JTQYAAAAAAAAAAwBBTk1GRgAAAAAAAAAAAAQAAAMAADIAAAJWUDhMLQAA' +
    'AC8EwAAQJyAQSNofeo35FxAU+T+agKDoOdMD+FUZMMg2cqyfiTzKRfQ/mpfTAABBTk1GTAAAAAAAAAAAAAQAAAMAAHgAAAJWUDhM' +
    'MwAAAC8EwAAQLyAQSNofeg0BQZH/owkIivwfTUBQ9JzpAXOjWwwUtG3DxtwdHoOwiP6HlfPGAgBBTk1GTAAAAAAAAAAAAAQAAAMA' +
    'AAUAAAJWUDhMNAAAAC8EwAAQLyAQSNofeg0BQZH/owkIivwfTUBQ9JzpAfynbmmgoG0bNpae8SiURfQ/hjjyDAFBTk1GRgAAAAAA' +
    'AAAAAAQAAAMAACwBAAJWUDhMLgAAAC8EwAAQJyAQSNofeo35FxAU+T+agKDoOdMD5pwZMMg2cq73/yCH8BH9j6t34gpBTk1GTAAA' +
    'AAAAAAAAAAQAAAMAAEYAAAJWUDhMMwAAAC8EwAAQLyAQSNofeg0BQZH/owkIivwfTUBQ9JzpAfaoWxooaNuGjbk7PAZlEf0PLeet' +
    'BgA=';

  { for each frame how long it is shown and the sum. Then how often all is shown }
  function FramesOf(const Text: RawByteString): string;
  var
    Coded: RawByteString;
    Data: TBytes;
    Info: TImageInfo;
    Movie: TMovingImage;

    function SumOf(Index: LongInt): string;
    var
      Bitmap: TSkBitmap;
      Pixels: AnsiString;
      X, Y: LongInt;
    begin
      Bitmap := Movie.Render(Index);
      Pixels := '';
      for Y := 0 to 3 do
        for X := 0 to 4 do
          Pixels := Pixels + IntToHex(Bitmap.Pixmap.Addr32(X, Y)^, 8) + ' ';
      Result := IntToHex(crc32(0, @Pixels[1], Length(Pixels) - 1), 8);
    end;

  var
    I: LongInt;
  begin
    EXPECT_TRUE(Base64Decode(SV(Text), Coded));
    Data := Bytes(Coded);
    EXPECT_TRUE(ReadImageInfo(Data, Info));
    Movie := OpenMovingImage(Data, Info);
    if Movie = nil then
      Exit('it does not move');
    Result := '';
    for I := 0 to Movie.Count - 1 do
      Result := Result + IntToStr(Movie.Duration(I)) + ' ' + SumOf(I) + ', ';
    Result := Result + IntToStr(Movie.Plays);
    { going back means to begin again }
    EXPECT_EQ(SumOf(3), Copy(Result, Pos('300 ', Result) + 4, 8));
    EXPECT_EQ(SumOf(1), Copy(Result, Pos('120 ', Result) + 4, 8));
    Movie.Free;
  end;

  { one frame only }
  function Moves(const Text: RawByteString): Boolean;
  var
    Info: TImageInfo;
    Movie: TMovingImage;
  begin
    ReadImageInfo(Bytes(Text), Info);
    Movie := OpenMovingImage(Bytes(Text), Info);
    Result := Movie <> nil;
    Movie.Free;
  end;

begin
  { 0 and 5 milliseconds stand for a tenth of a second. In a GIF the first time does not count as a repetition }
  EXPECT_EQ('50 90405542, 120 3FEC6221, 100 31E684DD, 300 CB7A8900, 70 36EF051D, 3', FramesOf(kGif));
  EXPECT_EQ('50 7BC37432, 120 74DA2787, 100 DA7584E5, 300 9D1C214A, 70 F3180DF7, 3', FramesOf(kPng));
  EXPECT_EQ('50 7BC37432, 120 526B1C85, 100 DA7584E5, 300 9D1C214A, 70 3376638D, 3', FramesOf(kWebp));
  EXPECT_FALSE(Moves('GIF89a'#6#0#5#0#129#0#0#255#0#0#0#255#0#0#0#255#9#9#9'!'#249#4#1#0#0#3#0','#1#0#0#0#5#0#5#0'@'#2 +
    #10#132#29#153#194#28'2@'#136'o'#20#0';'));
end;

procedure RegisterTests;
begin
  TEST('ImageDecoder', 'Sizes', Sizes);
  TEST('ImageDecoder', 'Broken', Broken);
  TEST('ImageDecoder', 'Svg', Svg);
  TEST('ImageDecoder', 'Png', Png);
  TEST('ImageDecoder', 'Gif', Gif);
  TEST('ImageDecoder', 'Moving', Moving);
  TEST('ImageDecoder', 'Bmp', Bmp);
  TEST('ImageDecoder', 'Jpeg', Jpeg);
  TEST('ImageDecoder', 'Webp', Webp);
end;

end.
