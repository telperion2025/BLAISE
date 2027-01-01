{ blink.image_data - ImageData: pixels as numbers. After Chromium 150's
  third_party/blink/renderer/core/html/canvas/image_data.* and
  third_party/blink/renderer/core/html/canvas/predefined_color_space.*. Copyright (C) 2008 Apple Inc., 2013, 2017 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.image_data;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.pixmap, skia.rect, v8.objects, blink.heap, blink.script_wrappable, blink.v8_binding;

type
  { How each of the four numbers of a pixel is kept: as a byte, or with a point, which goes beyond 0 and 1 as well. }
  TPixelFormat = (kUnorm8, kFloat16, kFloat32);
  { What the numbers mean. sRGB is what everything else in the browser uses. }
  TPredefinedColorSpace = (kSRGBSpace, kDisplayP3Space, kSRGBLinearSpace, kDisplayP3LinearSpace);

  { Pixels as a script sees them: four numbers for each, red, green, blue and alpha, line by line from the top. }
  TImageData = class(TScriptWrappable)
  private
    { Uint8ClampedArray, Float16Array or Float32Array }
    FData: TTagged;
  public
    Width, Height: LongInt;
    Format: TPixelFormat;
    Space: TPredefinedColorSpace;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function IsDetached: Boolean;
    { those of R, which is within Pixels, to the place where R begins at X and Y of this }
    procedure ReadFrom(const Pixels: TSkPixmap; const R: TSkIRect; X, Y: LongInt);
    { another one like this, with AData }
    function CopyWith(AData: TTagged): TImageData;
    { as they are drawn }
    function Premultiplied: TSkBitmap;
    property Data: TTagged read FData;
  end;

const
  kColorSpaceNames: array[TPredefinedColorSpace] of UnicodeString = ('srgb', 'display-p3', 'srgb-linear',
    'display-p3-linear');
  kPixelFormatNames: array[TPixelFormat] of UnicodeString = ('rgba-unorm8', 'rgba-float16', 'rgba-float32');

{ Settings is of ImageDataSettings, or nil. IsOfContext: for one that a context makes. nil if it threw }
function NewImageData(C: TCall; Width, Height: Int64; Settings: PIdlValue; IsOfContext: Boolean): TImageData;
function ColorSpaceOfName(const Name: UnicodeString): TPredefinedColorSpace;

procedure RegisterImageData;

implementation

uses
  Math, skia.color, v8.elements_kind, v8.execution, v8.js_array_buffer, blink.color, blink.idl, blink.image_encoder,
  v8.contexts, v8.roots;

const
  { what V8 allows at most }
  kMaximumLength = Int64(High(LongInt));
  { The arrays of JavaScript for them. }
  kKinds: array[TPixelFormat] of TElementsKind = (TElementsKind.UINT8_CLAMPED_ELEMENTS, TElementsKind.FLOAT16_ELEMENTS,
    TElementsKind.FLOAT32_ELEMENTS);
  kSpaces: array[TPredefinedColorSpace] of TColorSpace = (TColorSpace.kSRGB, TColorSpace.kDisplayP3,
    TColorSpace.kSRGBLinear, TColorSpace.kDisplayP3Linear);

function TImageData.CopyWith(AData: TTagged): TImageData;
begin
  Result := TImageData.Create;
  Result.FData := AData;
  Result.Width := Width;
  Result.Height := Height;
  Result.Format := Format;
  Result.Space := Space;
end;

procedure TImageData.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(FData);
end;

function TImageData.IdlInterface: LongInt;
begin
  Result := iImageData;
end;

{ The array may have gone to a worker, or have become shorter. Then there is nothing to draw. }
function TImageData.IsDetached: Boolean;
begin
  Result := IsOutOfBounds(FData) or (Int64(TypedArrayLength(FData)) < Int64(Width) * Height * 4);
end;

{ From sRGB to another colour space, with numbers from 0 to 1. }
procedure ToSpace(Space: TPredefinedColorSpace; var P: array of Single);
var
  Color: TColor;
begin
  Color := TColor.FromColorSpace(TColorSpace.kSRGB, P[0], P[1], P[2], P[3]);
  Color.ConvertToColorSpace(kSpaces[Space]);
  P[0] := Color.Param0;
  P[1] := Color.Param1;
  P[2] := Color.Param2;
end;

{ And back. }
procedure FromSpace(Space: TPredefinedColorSpace; var P: array of Single);
var
  Color: TSkColor4f;
begin
  Color := TColor.FromColorSpace(kSpaces[Space], P[0], P[1], P[2], P[3]).ToSkColor4f;
  P[0] := Color.R;
  P[1] := Color.G;
  P[2] := Color.B;
end;

{ getImageData: from the canvas into the array. }
procedure TImageData.ReadFrom(const Pixels: TSkPixmap; const R: TSkIRect; X, Y: LongInt);
var
  Row, Column, I, Step: LongInt;
  Dst: PByte;
  Bytes: array[0..3] of Byte;
  Numbers: array[0..3] of Single;
  { the last pixel, as neighbours are often the same }
  Last: TSkPMColor;
  HasLast: Boolean;
begin
  Step := ElementSize(kKinds[Format]);
  HasLast := False;
  Last := 0;
  for Row := 0 to R.Bottom - R.Top - 1 do
  begin
    Dst := TypedArrayData(FData) + (Int64(Y + Row) * Width + X) * 4 * Step;
    for Column := R.Left to R.Right - 1 do
    begin
      { The usual case needs no numbers with a point. }
      if (Format = kUnorm8) and (Space = kSRGBSpace) then
      begin
        Unpremultiply(Pixels.Addr32(Column, R.Top + Row)^, Dst);
        Inc(Dst, 4);
        Continue;
      end;
      if not HasLast or (Last <> Pixels.Addr32(Column, R.Top + Row)^) then
      begin
        Last := Pixels.Addr32(Column, R.Top + Row)^;
        HasLast := True;
        Unpremultiply(Last, @Bytes[0]);
        for I := 0 to 3 do
          Numbers[I] := Bytes[I] / 255;
        if Space <> kSRGBSpace then
          ToSpace(Space, Numbers);
        { Bytes go from 0 to 255. }
        if Format = kUnorm8 then
          for I := 0 to 3 do
            Numbers[I] := EnsureRange(Numbers[I], 0, 1) * 255;
      end;
      for I := 0 to 3 do
      begin
        StoreDouble(Dst, kKinds[Format], Numbers[I]);
        Inc(Dst, Step);
      end;
    end;
  end;
end;

{ putImageData: from the array to a picture that can be drawn. There the colours are multiplied with alpha. }
function TImageData.Premultiplied: TSkBitmap;
var
  X, Y, I, Step: LongInt;
  Src: PByte;
  Dst: PSkPMColor;
  Numbers: array[0..3] of Single;
  Bytes: array[0..3] of Byte;

  function Pixel: TSkPMColor; inline;
  begin
    Pixel := SkPreMultiplyColor((LongWord(Bytes[3]) shl 24) or (LongWord(Bytes[0]) shl 16) or
      (LongWord(Bytes[1]) shl 8) or Bytes[2]);
  end;

begin
  Result.Allocate(Width, Height);
  Step := ElementSize(kKinds[Format]);
  Src := TypedArrayData(FData);
  for Y := 0 to Height - 1 do
  begin
    Dst := Result.Pixmap.Addr32(0, Y);
    for X := 0 to Width - 1 do
    begin
      if (Format = kUnorm8) and (Space = kSRGBSpace) then
      begin
        PLongWord(@Bytes[0])^ := PLongWord(Src)^;
        Inc(Src, 4);
      end
      else
      begin
        for I := 0 to 3 do
        begin
          Numbers[I] := LoadDouble(Src, kKinds[Format]);
          { A script can write anything into its array. }
          if IsNan(Numbers[I]) then
            Numbers[I] := 0;
          if Format = kUnorm8 then
            Numbers[I] := Numbers[I] / 255;
          Inc(Src, Step);
        end;
        if Space <> kSRGBSpace then
          FromSpace(Space, Numbers);
        for I := 0 to 3 do
          Bytes[I] := Trunc(EnsureRange(Numbers[I], 0, 1) * 255 + 0.5);
      end;
      Dst^ := Pixel;
      Inc(Dst);
    end;
  end;
end;

{ sRGB if it is none of the others. }
function ColorSpaceOfName(const Name: UnicodeString): TPredefinedColorSpace;
begin
  Result := High(TPredefinedColorSpace);
  while (Result > kSRGBSpace) and (kColorSpaceNames[Result] <> Name) do
    Dec(Result);
end;

{ Bytes if it is none of the others. }
function FormatOfName(const Name: UnicodeString): TPixelFormat;
begin
  Result := High(TPixelFormat);
  while (Result > kUnorm8) and (kPixelFormatNames[Result] <> Name) do
    Dec(Result);
end;

{ What a script says about colours and numbers. }
procedure TakeSettings(Data: TImageData; Settings: PIdlValue);
begin
  if Settings = nil then
    Exit;
  if Settings.Field('colorSpace') <> nil then
    Data.Space := ColorSpaceOfName(Settings.FieldText('colorSpace'));
  if Settings.Field('pixelFormat') <> nil then
    Data.Format := FormatOfName(Settings.FieldText('pixelFormat'));
end;

{ how large a side may be. False if it threw }
function CheckSide(C: TCall; Side: Int64; const Name: UnicodeString): Boolean;
begin
  if Side = 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The source ' + Name + ' is zero or not a number.')
  else if Side > High(LongInt) then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The requested image size exceeds the supported range.');
  Result := not C.HasThrown;
end;

{ Makes one with all pixels transparent. }
function NewImageData(C: TCall; Width, Height: Int64; Settings: PIdlValue; IsOfContext: Boolean): TImageData;
const
  kArrays: array[TPixelFormat] of TNativeSlot = (TNativeSlot.sUint8ClampedArray,
    TNativeSlot.sFloat16Array, TNativeSlot.sFloat32Array);
var
  Count: Double;
begin
  Result := nil;
  if not CheckSide(C, Width, 'width') or not CheckSide(C, Height, 'height') then
    Exit;
  { A number with a point cannot overflow here. }
  Count := Double(Width) * Height * 4;
  if not IsOfContext and (Count > High(LongWord)) then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The requested image size exceeds the supported range.');
    Exit;
  end;
  Result := TImageData.Create;
  Result.Width := Width;
  Result.Height := Height;
  TakeSettings(Result, Settings);
  if Count * ElementSize(kKinds[Result.Format]) > kMaximumLength then
  begin
    C.ThrowRange('Out of memory at ImageData creation.');
    Exit(nil);
  end;
  { All zeros, which is transparent black. }
  Result.FData := Construct(Native(kArrays[Result.Format]), [NewNumber(Count)]);
end;

{ new ImageData(width, height, settings) or new ImageData(array, width, height, settings). }
procedure NewImageDataByScript(C: TCall);
var
  Data: TImageData;
  View: TTagged;
  Kind: TPixelFormat;
  Count, Pixels, Height: Int64;
begin
  if C.Args[0].Kind = TIdlKind.kUnsignedLong then
  begin
    Data := nil;
    if C.Has(2) then
      Data := NewImageData(C, C.Int(0), C.Int(1), C.Args[2], False)
    else
      Data := NewImageData(C, C.Int(0), C.Int(1), nil, False);
    if Data <> nil then
      C.Return(Data);
    Exit;
  end;
  if not CheckSide(C, C.Int(1), 'width') or C.Has(2) and not CheckSide(C, C.Int(2), 'height') then
    Exit;
  { The array is not copied: what the script changes in it later counts. }
  View := C.Value(0);
  Data := TImageData.Create;
  TakeSettings(Data, C.Args[3]);
  { The array has to be of the kind that the settings say. }
  Kind := kUnorm8;
  while kKinds[Kind] <> KindOf(View) do
    Inc(Kind);
  if Kind <> Data.Format then
  begin
    case Kind of
      kUnorm8: C.Throw(TDOMExceptionCode.kInvalidStateError, 'Uint8ClampedArray must use rgba-unorm8 pixelFormat.');
      kFloat16: C.Throw(TDOMExceptionCode.kInvalidStateError, 'Float16Array must use rgba-float16 pixelFormat.');
      kFloat32: C.Throw(TDOMExceptionCode.kInvalidStateError, 'Float32Array must use rgba-float32 pixelFormat.');
    end;
    Exit;
  end;
  { And its length has to be that of a rectangle. }
  Count := TypedArrayLength(View);
  Pixels := Count div 4;
  Height := Pixels div C.Int(1);
  if Count = 0 then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The input data has zero elements.')
  else if Count mod 4 <> 0 then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The input data length is not a multiple of 4.')
  else if Pixels mod C.Int(1) <> 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The input data length is not a multiple of (4 * width).')
  else if C.Has(2) and (C.Int(2) <> Height) then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The input data length is not equal to (4 * width * height).');
  if C.HasThrown then
    Exit;
  Data.Width := C.Int(1);
  Data.Height := Height;
  Data.FData := View;
  C.Return(Data);
end;

function This(C: TCall): TImageData; inline;
begin
  Result := TImageData(C.This);
end;

procedure GetWidth(C: TCall); begin C.ReturnInt(This(C).Width); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(This(C).Height); end;
procedure GetSpace(C: TCall); begin C.ReturnText(kColorSpaceNames[This(C).Space]); end;
procedure GetFormat(C: TCall); begin C.ReturnText(kPixelFormatNames[This(C).Format]); end;
procedure GetData(C: TCall); begin C.ReturnValue(This(C).FData); end;

procedure RegisterImageData;
begin
  Method(ImageData_constructor, NewImageDataByScript);
  Getter(ImageData_width, GetWidth);
  Getter(ImageData_height, GetHeight);
  Getter(ImageData_colorSpace, GetSpace);
  Getter(ImageData_pixelFormat, GetFormat);
  Getter(ImageData_data, GetData);
end;

end.
