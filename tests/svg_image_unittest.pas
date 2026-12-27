{ svg_image_unittest - after Chromium 150's third_party/blink/renderer/core/svg/graphics/svg_image_test.cc, and more.
  Copyright 2016 The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  Not here: those about animations, layout shifts and the frame that Chromium puts such a picture in. }
unit svg_image_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, gfx.geometry, blaise.testing, blink.heap, blink.image, blink.image_resource,
  blink.svg_image, cc.paint_image, cc.paint_op_buffer, skia.blend_mode, skia.canvas, skia.pixmap;

const
  kSpace = 'xmlns=''http://www.w3.org/2000/svg''';

{ a picture from the text of a file; the fragment is what stands behind # in its address }
function ImageOf(const Text: RawByteString; const Fragment: RawByteString = ''): TSVGImage;
var
  Data: TBytes;
begin
  SetLength(Data, Length(Text));
  Move(Text[1], Data[0], Length(Text));
  Result := TSVGImage.Create(Data, Fragment);
end;

{ the pixel in the middle, drawn that large }
function ColorOf(Image: TSVGImage; Size: LongInt; Zoom: Single): string;
var
  Holder: TPersistent<TSVGImage>;
  Drawing: IImage;
  Recorder: TPaintRecorder;
  List: TDisplayItemList;
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Place: TRectF;
begin
  { keeps the picture alive while it is drawn }
  Holder.Obj := Image;
  Place := TRectF.Create(0, 0, Size, Size);
  Drawing := Image.GetImage(Place.Size, Zoom);
  List := TDisplayItemList.Create;
  Recorder := TPaintRecorder.Create;
  try
    { drawn into a list first, as a page would do it }
    Drawing.Draw(Recorder, Place, Place, kSkBlendSrcOver, kFilterNone);
    List.Push(MakeDrawRecordOp(Recorder.Finish, True));
    List.EndPaintOfUnpaired(TRect.Create(0, 0, Size, Size));
    Bitmap.Allocate(Size, Size);
    Canvas := TSkCanvas.Create(Bitmap.Pixmap);
    List.Raster(Canvas);
    Canvas.Free;
  finally
    Recorder.Free;
    List.Free;
  end;
  Result := IntToHex(Bitmap.Pixmap.Addr32(Size div 2, Size div 2)^, 8);
end;

{ it needs an svg with its namespace, and must be right as XML }
procedure IsSizeAvailable;
begin
  EXPECT_TRUE(ImageOf('<svg ' + kSpace + '></svg>').IsValid);
  EXPECT_FALSE(ImageOf('<notsvg></notsvg>').IsValid);
  EXPECT_FALSE(ImageOf('<notsvg ' + kSpace + '></notsvg>').IsValid);
  { it is not closed }
  EXPECT_FALSE(ImageOf('<svg ' + kSpace + '><g></svg>').IsValid);
end;

{ 100 pixels with a zoom of 2 are 50 for its style sheet }
procedure PaintFrameForCurrentFrameWithMQAndZoom;
const
  kText = '<svg ' + kSpace + ' viewBox=''0 0 10 10''><style>@media(max-width:50px){rect{fill:blue}}</style>' +
    '<rect width=''10'' height=''10'' fill=''red''/></svg>';
begin
  EXPECT_EQ('FF0000FF', ColorOf(ImageOf(kText), 100, 2));
  EXPECT_EQ('FFFF0000', ColorOf(ImageOf(kText), 100, 1));
end;

{ width and height, if it says them, and how they belong together }
function SizeOf_(Image: TSVGImage): string;
begin
  Result := '';
  if Image.Sizing.HasWidth then
    Result := IntToStr(Round(Image.Sizing.Width));
  Result := Result + 'x';
  if Image.Sizing.HasHeight then
    Result := Result + IntToStr(Round(Image.Sizing.Height));
  Result := Result + ' ' + IntToStr(Round(Image.Sizing.RatioWidth)) + ':' +
    IntToStr(Round(Image.Sizing.RatioHeight));
end;

procedure NaturalSize;
begin
  EXPECT_EQ('30x20 30:20', SizeOf_(ImageOf('<svg ' + kSpace + ' width=''30'' height=''20''/>')));
  { the height is not said, only the shape }
  EXPECT_EQ('30x 4:3', SizeOf_(ImageOf('<svg ' + kSpace + ' width=''30'' viewBox=''0 0 4 3''/>')));
  EXPECT_EQ('x 0:0', SizeOf_(ImageOf('<svg ' + kSpace + '/>')));
  { it may be stretched as one likes }
  EXPECT_EQ('x 0:0', SizeOf_(ImageOf('<svg ' + kSpace + ' width=''30'' viewBox=''0 0 4 3'' ' +
    'preserveAspectRatio=''none''/>')));
end;

{ a part of the picture by its name, or written into the address }
procedure Views;
const
  kText = '<svg ' + kSpace + ' viewBox=''0 0 20 10''><style>:target{fill:lime}</style><rect id=''a'' width=''10'' ' +
    'height=''10'' fill=''red''/><rect x=''10'' width=''10'' height=''10'' fill=''blue''/>' +
    '<view id=''v'' viewBox=''10 0 10 10''/></svg>';
begin
  EXPECT_EQ('x 10:10', SizeOf_(ImageOf(kText, 'v')));
  EXPECT_EQ('FF0000FF', ColorOf(ImageOf(kText, 'v'), 10, 1));
  EXPECT_EQ('FFFF0000', ColorOf(ImageOf(kText, 'svgView(viewBox(0,0,10,10))'), 10, 1));
  { the part that is meant can look different }
  EXPECT_EQ('FF00FF00', ColorOf(ImageOf('<svg ' + kSpace + '><style>:target{fill:lime}</style>' +
    '<rect id=''a'' width=''50'' height=''50'' fill=''red''/></svg>', 'a'), 20, 2.5));
end;

procedure RegisterTests;
begin
  TEST('SVGImageTest', 'IsSizeAvailable', IsSizeAvailable);
  TEST('SVGImageTest', 'PaintFrameForCurrentFrameWithMQAndZoom', PaintFrameForCurrentFrameWithMQAndZoom);
  TEST('SVGImageTest', 'NaturalSize', NaturalSize);
  TEST('SVGImageTest', 'Views', Views);
end;

end.
