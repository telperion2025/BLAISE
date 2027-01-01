{ skia.color_space - which colours three numbers stand for, and how to get from one space
  to another. After src/core/SkColorSpace.cpp and SkColorSpaceXformSteps.cpp of the Skia
  that is in Chromium 150. Copyright 2016 Google Inc., Copyright 2018 Google Inc. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: no PQ and HLG, which are for films. }
unit skia.color_space;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.pixmap, skia.raster_pipeline, skia.skcms;

type
  { how much light each byte of red, of green and of blue is }
  TSkLinearBytes = array[0..2, Byte] of Single;

  TSkColorSpace = record
    Transfer: TSkTransferFunction;
    ToXYZD50: TSkMatrix3x3;
    class function Create(const ATransfer: TSkTransferFunction;
      const AToXYZD50: TSkMatrix3x3): TSkColorSpace; static;
    class function SRGB: TSkColorSpace; static;
    class function SRGBLinear: TSkColorSpace; static;
    { of a picture. Numbers that are nearly those of a well-known one become just those. False if it is none that can be
      used }
    class function MakeForImage(const ATransfer: TSkTransferFunction; const AToXYZD50: TSkMatrix3x3;
      out Space: TSkColorSpace): Boolean; static;
    function HasSameTransfer(const Other: TSkColorSpace): Boolean;
    function HasSameGamut(const Other: TSkColorSpace): Boolean;
    { do colours look the same in both, or almost? }
    function IsNearly(const Other: TSkColorSpace): Boolean;
    function LinearBytes: TSkLinearBytes;
  end;

  { of a colour: is it multiplied by alpha }
  TSkAlphaType = (kSkUnpremul, kSkPremul);

{ steps from colours of one space to those of another }
procedure SkAppendColorSpaceSteps(var P: TSkRasterPipeline; const Src: TSkColorSpace;
  SrcAlpha: TSkAlphaType; const Dst: TSkColorSpace; DstAlpha: TSkAlphaType);
{ do the same bytes look alike in two spaces, or almost? }
function SkLookNearlyEqual(const LinearA: TSkLinearBytes; const ToXYZA: TSkMatrix3x3; const LinearB: TSkLinearBytes;
  const ToXYZB: TSkMatrix3x3): Boolean;
function SkIsUsableTransfer(const T: TSkTransferFunction): Boolean;
{ changes the colours of a picture, which are not multiplied by alpha, to those of sRGB, which then are }
procedure SkConvertToSRGB(const Pixels: TSkPixmap; const Src: TSkColorSpace);

implementation

uses Math, skia.color;

{ a curve, and the colours that red, green and blue are }
class function TSkColorSpace.Create(const ATransfer: TSkTransferFunction;
  const AToXYZD50: TSkMatrix3x3): TSkColorSpace;
begin
  Result.Transfer := ATransfer;
  Result.ToXYZD50 := AToXYZD50;
end;

{ what screens and pages use }
class function TSkColorSpace.SRGB: TSkColorSpace;
begin
  Result := Create(kSkTransferSRGB, kSkGamutSRGB);
end;

{ the same colours with a straight curve }
class function TSkColorSpace.SRGBLinear: TSkColorSpace;
begin
  Result := Create(kSkTransferLinear, kSkGamutSRGB);
end;

{ compared byte for byte }
function TSkColorSpace.HasSameTransfer(const Other: TSkColorSpace): Boolean;
begin
  Result := CompareByte(Transfer, Other.Transfer, SizeOf(Transfer)) = 0;
end;

function TSkColorSpace.HasSameGamut(const Other: TSkColorSpace): Boolean;
begin
  Result := CompareByte(ToXYZD50, Other.ToXYZD50, SizeOf(ToXYZD50)) = 0;
end;

{ True if it changes nothing }
function IsLinear(const T: TSkTransferFunction): Boolean;
begin
  { bytes are compared, so only the exact numbers count }
  Result := CompareByte(T, kSkTransferLinear, SizeOf(T)) = 0;
end;

function IsNear(A, B: Single): Boolean; inline;
begin
  Result := Abs(A - B) < Single(0.001);
end;

function IsNearlySRGB(const T: TSkTransferFunction): Boolean;
begin
  Result := IsNear(T.A, kSkTransferSRGB.A) and IsNear(T.B, kSkTransferSRGB.B) and IsNear(T.C, kSkTransferSRGB.C) and
    IsNear(T.D, kSkTransferSRGB.D) and IsNear(T.E, 0) and IsNear(T.F, 0) and IsNear(T.G, kSkTransferSRGB.G);
end;

{ is it only a power of G? }
function IsNearlyPower(const T: TSkTransferFunction; G: Single): Boolean;
begin
  Result := IsNear(T.A, 1) and IsNear(T.B, 0) and IsNear(T.E, 0) and IsNear(T.G, G) and (T.D <= 0);
end;

{ files have such numbers with small errors }
function IsNearlySRGBGamut(const M: TSkMatrix3x3): Boolean;
var
  Row, Column: LongInt;
begin
  Result := True;
  for Row := 0 to 2 do
    for Column := 0 to 2 do
      Result := Result and (Abs(M.Vals[Row, Column] - kSkGamutSRGB.Vals[Row, Column]) < Single(0.01));
end;

function SkIsUsableTransfer(const T: TSkTransferFunction): Boolean;
begin
  { powers and factors that would go down or give no number are not used }
  Result := not IsInfinite(T.A + T.B + T.C + T.D + T.E + T.F + T.G) and (T.A >= 0) and (T.C >= 0) and (T.D >= 0) and
    (T.G >= 0) and (T.A * T.D + T.B >= 0);
end;

class function TSkColorSpace.MakeForImage(const ATransfer: TSkTransferFunction; const AToXYZD50: TSkMatrix3x3;
  out Space: TSkColorSpace): Boolean;
var
  Inverse: TSkMatrix3x3;
  T: TSkTransferFunction;
begin
  T := ATransfer;
  Space := Create(T, AToXYZD50);
  { most pictures are sRGB, or nearly }
  if Space.IsNearly(SRGB) then
  begin
    Space := SRGB;
    Exit(True);
  end;
  if not InvertMatrix(AToXYZD50, Inverse) or not SkIsUsableTransfer(T) then
    Exit(False);
  Result := True;
  { the known curves have faster steps }
  if IsNearlySRGB(T) then
    T := kSkTransferSRGB
  else if IsNearlyPower(T, Single(2.2)) then
    T := kSkTransfer2Dot2
  else if IsNearlyPower(T, 1) or IsNear(T.C, 1) and IsNear(T.F, 0) and (T.D >= 1) then
    T := kSkTransferLinear
  else
    Exit;
  Space.Transfer := T;
  { the colours themselves too, where the curve is known }
  if (IsNearlySRGB(T) or IsLinear(T)) and IsNearlySRGBGamut(AToXYZD50) then
    Space.ToXYZD50 := kSkGamutSRGB;
end;

function SkLookNearlyEqual(const LinearA: TSkLinearBytes; const ToXYZA: TSkMatrix3x3; const LinearB: TSkLinearBytes;
  const ToXYZB: TSkMatrix3x3): Boolean;
const
  { most bytes there are, in no order }
  kBytes: array[0..251] of Byte = (
    8, 179, 128, 204, 253, 38, 134, 184, 68, 102, 32, 138, 99, 39, 169, 215, 119, 26, 3, 223, 95, 239, 52, 132, 114,
    74, 81, 234, 97, 116, 244, 205, 30, 154, 173, 12, 51, 159, 122, 153, 61, 226, 236, 178, 229, 55, 181, 220, 191,
    194, 160, 126, 168, 82, 131, 18, 180, 245, 163, 22, 246, 69, 235, 252, 57, 108, 14, 6, 152, 240, 255, 171, 242,
    20, 227, 177, 238, 96, 85, 16, 211, 70, 200, 149, 155, 146, 127, 145, 100, 151, 109, 19, 165, 208, 195, 164,
    137, 254, 182, 248, 64, 201, 45, 209, 5, 147, 207, 210, 113, 162, 83, 225, 9, 31, 15, 231, 115, 37, 58, 53, 24,
    49, 197, 56, 120, 172, 48, 21, 214, 129, 111, 11, 50, 187, 196, 34, 60, 103, 71, 144, 47, 203, 77, 80, 232, 140,
    222, 250, 206, 166, 247, 139, 249, 221, 72, 106, 27, 199, 117, 54, 219, 135, 118, 40, 79, 41, 251, 46, 93, 212,
    92, 233, 148, 28, 121, 63, 123, 158, 105, 59, 29, 42, 143, 23, 0, 107, 176, 87, 104, 183, 156, 193, 189, 90,
    188, 65, 190, 17, 198, 7, 186, 161, 1, 124, 78, 125, 170, 133, 174, 218, 67, 157, 75, 101, 89, 217, 62, 33, 141,
    228, 25, 35, 91, 230, 4, 2, 13, 73, 86, 167, 237, 84, 243, 44, 185, 66, 130, 110, 150, 142, 216, 88, 112, 36,
    224, 136, 202, 76, 94, 98, 175, 213);

  function ToByte(const Linear: TSkLinearBytes; const ToXYZ: TSkMatrix3x3; Pixel, Row: LongInt): LongInt;
  var
    Column: LongInt;
    Sum: Single;
  begin
    { one number of the result, in linear light }
    Sum := 0;
    { light from all three into one number of XYZ }
    for Column := 0 to 2 do
      Sum := Sum + ToXYZ.Vals[Row, Column] * Linear[Column, kBytes[Pixel * 3 + Column]];
    Result := Trunc(EnsureRange(Sum, 0, 1) * 255 + Single(0.5));
  end;

var
  Pixel, Row: LongInt;
begin
  { three bytes are a pixel, so 84 of them }
  for Pixel := 0 to 83 do
    for Row := 0 to 2 do
      { one step more or less is not seen }
      if Abs(ToByte(LinearA, ToXYZA, Pixel, Row) - ToByte(LinearB, ToXYZB, Pixel, Row)) > 1 then
        Exit(False);
  Result := True;
end;

function TSkColorSpace.LinearBytes: TSkLinearBytes;
var
  I, Channel: LongInt;
begin
  for I := 0 to 255 do
  begin
    { the same curve for all three }
    Result[0, I] := EvaluateTransferApproximate(Transfer, I * Single(1 / 255));
    for Channel := 1 to 2 do
      Result[Channel, I] := Result[0, I];
  end;
end;

{ True if nobody could see the difference }
function TSkColorSpace.IsNearly(const Other: TSkColorSpace): Boolean;
begin
  Result := SkLookNearlyEqual(LinearBytes, ToXYZD50, Other.LinearBytes, Other.ToXYZD50);
end;

{ only the steps that are really needed are added }
procedure SkAppendColorSpaceSteps(var P: TSkRasterPipeline; const Src: TSkColorSpace;
  SrcAlpha: TSkAlphaType; const Dst: TSkColorSpace; DstAlpha: TSkAlphaType);
var
  Unpremul, Linearize, ChangeGamut, Encode, Premul: Boolean;
  FromXYZD50, M: TSkMatrix3x3; Numbers: PSingle; Row, Column: LongInt;
begin
  { which of the steps are needed at all }
  Linearize := not IsLinear(Src.Transfer);
  Encode := not IsLinear(Dst.Transfer);
  Unpremul := SrcAlpha = kSkPremul;
  Premul := DstAlpha = kSkPremul;
  ChangeGamut := not Src.HasSameGamut(Dst);
  { there and back again would be for nothing }
  if Linearize and Encode and not ChangeGamut and Src.HasSameTransfer(Dst) then
  begin
    Linearize := False;
    Encode := False;
  end;
  { the same for dividing by alpha and multiplying again }
  if Unpremul and Premul and not Linearize and not Encode then
  begin
    Unpremul := False;
    Premul := False;
  end;
  if Unpremul then P.Append(TSkPipelineOp.Unpremul);
  if Linearize then P.AppendTransferFunction(Src.Transfer);
  { from the one space over XYZ to the other }
  if ChangeGamut then
  begin
    if not InvertMatrix(Dst.ToXYZD50, FromXYZD50) then InvertMatrix(kSkGamutSRGB, FromXYZD50);
    M := ConcatMatrices(FromXYZD50, Src.ToXYZD50);
    Numbers := P.Arena.AllocSingles(9);
    for Row := 0 to 2 do
      { the steps want it by columns }
      for Column := 0 to 2 do Numbers[Column * 3 + Row] := M.Vals[Row, Column];
    P.Append(TSkPipelineOp.Matrix3x3, Numbers);
  end;
  { the other way round for the target }
  if Encode then P.AppendTransferFunction(InvertTransferApproximate(Dst.Transfer));
  if Premul then P.Append(TSkPipelineOp.Premul);
end;

{ the picture is changed where it is }
procedure SkConvertToSRGB(const Pixels: TSkPixmap; const Src: TSkColorSpace);
var
  Arena: TSkPipelineArena;
  P: TSkRasterPipeline;
  Memory: TSkMemoryContext;
begin
  { read, changed and written back at the same place }
  Arena := TSkPipelineArena.Create;
  P := TSkRasterPipeline.Create(Arena);
  Memory.Pixels := Pointer(Pixels.Pixels);
  Memory.Stride := Pixels.RowBytes div 4;
  P.AppendLoad(kSkN32, @Memory);
  SkAppendColorSpaceSteps(P, Src, kSkUnpremul, TSkColorSpace.SRGB, kSkPremul);
  P.AppendStore(kSkN32, @Memory);
  P.Run(0, 0, Pixels.Width, Pixels.Height);
  Arena.Free;
end;

end.
