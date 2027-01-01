{ skia.icc - reads the profiles that pictures bring along, which say what their colours
  look like, and changes colours as they say. After modules/skcms/skcms.cc and
  SkColorSpace::Make in src/core/SkColorSpace.cpp of the Skia that is in Chromium 150, and
  ImageDecoder::UpdateSkImageColorSpaceAndTransform in Chromium's
  third_party/blink/renderer/platform/image-decoders/image_decoder.cc. Copyright 2018 Google
  Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: only profiles with a curve for each colour and a matrix are read,
  or with one curve for grey. Those with tables of whole colours, as for printers, are not. }
unit skia.icc;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses SysUtils, skia.color_space, skia.pixmap, skia.skcms;

type
  TSkIccProfile = record
  private type
    TCurve = record
      { big-endian numbers of two bytes; if there are none it is Parametric }
      Table: PByte;
      Count: LongInt;
      Parametric: TSkTransferFunction;
      function Evaluate(X: Single): Single;
    end;
  private
    FData: TBytes;
    FCurves: array[0..2] of TCurve;
    FToXYZD50: TSkMatrix3x3;
    function Long(Offset: SizeInt): LongWord;
    { four bytes, with 16 bits behind the point }
    function Fixed(Offset: SizeInt): Single;
    function FindTag(const Name: AnsiString; out Offset, Size: SizeInt): Boolean;
    function ReadCurve(const Name: AnsiString; out Curve: TCurve): Boolean;
    function ReadColumn(const Name: AnsiString; Column: LongInt): Boolean;
    function LinearBytes: TSkLinearBytes;
  public
    IsGray: Boolean;
    { False if it is broken, or not one of those that are read }
    function Read(const Data: TBytes): Boolean;
    { the one that comes nearest to it }
    function ColorSpace: TSkColorSpace;
    { do colours look the same in Space, or almost? }
    function IsNearly(const Space: TSkColorSpace): Boolean;
    { changes colours of the profile, which are not multiplied by alpha, to those of Space }
    procedure Convert(const Pixels: TSkPixmap; const Space: TSkColorSpace; Dst: TSkAlphaType);
  end;

implementation

uses Math, skia.color;

{ what a stored number stands for as light }
function TSkIccProfile.TCurve.Evaluate(X: Single): Single;
var
  Place, Part, Low_, High_: Single;
  At: LongInt;

  function Entry(Index: LongInt): Single;
  begin
    { the entries go from 0 to 65535 }
    Result := (Table[2 * Index] shl 8 or Table[2 * Index + 1]) * Single(1 / 65535);
  end;

begin
  { a formula, or numbers to look up }
  if Count = 0 then
    Exit(EvaluateTransferApproximate(Parametric, X));
  { between two entries, in proportion }
  Place := EnsureRange(X, 0, 1) * Single(Count - 1);
  At := Trunc(Place);
  Part := Place - At;
  Low_ := Entry(At);
  High_ := Low_;
  if Part > 0 then
    High_ := Entry(At + 1);
  Result := Low_ + Single(Single(High_ - Low_) * Part);
end;

function TSkIccProfile.Long(Offset: SizeInt): LongWord;
begin
  { numbers in the file have their highest byte first }
  Result := LongWord(FData[Offset]) shl 24 or LongWord(FData[Offset + 1]) shl 16 or
    LongWord(FData[Offset + 2]) shl 8 or FData[Offset + 3];
end;

function TSkIccProfile.Fixed(Offset: SizeInt): Single;
begin
  { with 16 bits for the fraction }
  Result := LongInt(Long(Offset)) * Single(1 / 65536);
end;

function SignatureOf(const Name: AnsiString): LongWord;
begin
  { names in it are four letters, compared as a number }
  Result := LongWord(Ord(Name[1])) shl 24 or LongWord(Ord(Name[2])) shl 16 or LongWord(Ord(Name[3])) shl 8 or
    Ord(Name[4]);
end;

const
  kHeaderSize = 132;

function TSkIccProfile.FindTag(const Name: AnsiString; out Offset, Size: SizeInt): Boolean;
var
  I: SizeInt;
begin
  { a list of what is in it, with where and how long }
  for I := 0 to SizeInt(Long(128)) - 1 do
    if Long(kHeaderSize + I * 12) = SignatureOf(Name) then
    begin
      Offset := Long(kHeaderSize + I * 12 + 4);
      Size := Long(kHeaderSize + I * 12 + 8);
      Exit(True);
    end;
  Result := False;
end;

{ a table, or one of a few formulas }
function TSkIccProfile.ReadCurve(const Name: AnsiString; out Curve: TCurve): Boolean;
const
  kSizes: array[0..4] of LongInt = (4, 12, 16, 20, 28);
var
  Offset, Size: SizeInt;
  Entries: LongWord;
  Kind: LongInt;
begin
  Result := False;
  { a straight line if nothing is found }
  Curve := Default(TCurve);
  Curve.Parametric := kSkTransferLinear;
  if not FindTag(Name, Offset, Size) or (Size < 12) then
    Exit;
  { a table, a single power, or nothing for a straight line }
  if Long(Offset) = SignatureOf('curv') then
  begin
    Entries := Long(Offset + 8);
    { more than there is in it }
    if (Entries > 1 shl 24) or (Size < 12 + SizeInt(Entries) * 2) then
      Exit;
    if Entries = 1 then
      Curve.Parametric.G := (FData[Offset + 12] shl 8 or FData[Offset + 13]) * Single(1 / 256)
    else if Entries > 1 then
    begin
      Curve.Table := @FData[Offset + 12];
      Curve.Count := Entries;
    end;
    Exit(True);
  end;
  { one of five formulas, each with more numbers than the one before }
  Kind := FData[Offset + 8] shl 8 or FData[Offset + 9];
  if (Long(Offset) <> SignatureOf('para')) or (Kind > 4) then
    Exit;
  { the numbers of the formula have to be there }
  if Size < 12 + kSizes[Kind] then
    Exit;
  Offset := Offset + 12;
  { the exponent }
  Curve.Parametric.G := Fixed(Offset);
  if Kind >= 1 then
  begin
    Curve.Parametric.A := Fixed(Offset + 4);
    Curve.Parametric.B := Fixed(Offset + 8);
  end;
  { where the formula changes over to the straight part }
  case Kind of
    1, 2:
      begin
        { a division by it would fail }
        if Curve.Parametric.A = 0 then
          Exit;
        Curve.Parametric.D := -Curve.Parametric.B / Curve.Parametric.A;
        if Kind = 2 then
        begin
          Curve.Parametric.E := Fixed(Offset + 12);
          Curve.Parametric.F := Curve.Parametric.E;
        end;
      end;
    3, 4:
      begin
        { the straight part near 0 }
        Curve.Parametric.C := Fixed(Offset + 12);
        Curve.Parametric.D := Fixed(Offset + 16);
        if Kind = 4 then
        begin
          Curve.Parametric.E := Fixed(Offset + 20);
          Curve.Parametric.F := Fixed(Offset + 24);
        end;
      end;
  end;
  { one that can't be turned round is no use }
  Result := SkIsUsableTransfer(Curve.Parametric);
end;

function TSkIccProfile.ReadColumn(const Name: AnsiString; Column: LongInt): Boolean;
var
  Offset, Size: SizeInt;
  Row: LongInt;
begin
  Result := FindTag(Name, Offset, Size) and (Size >= 20) and (Long(Offset) = SignatureOf('XYZ '));
  if Result then
    { a column of the matrix: how much X, Y and Z this colour has }
    for Row := 0 to 2 do
      FToXYZD50.Vals[Row, Column] := Fixed(Offset + 8 + Row * 4);
end;

function TSkIccProfile.Read(const Data: TBytes): Boolean;
var
  I, Tags: SizeInt;
begin
  Result := False;
  FData := Data;
  { too short to have even a list }
  if Length(FData) < kHeaderSize then
    Exit;
  Tags := Long(128);
  { its mark, its length, the version, and the white that all have to have }
  if (Long(36) <> SignatureOf('acsp')) or (Long(0) > Length(FData)) or (Long(0) < kHeaderSize + Tags * 12) or
    (FData[8] > 4) or (Abs(Fixed(68) - Single(0.9642)) > Single(0.01)) or (Abs(Fixed(72) - 1) > Single(0.01)) or
    (Abs(Fixed(76) - Single(0.8249)) > Single(0.01)) then
    Exit;
  { no entry may go beyond the end }
  for I := 0 to Tags - 1 do
    if (Long(kHeaderSize + I * 12 + 8) < 4) or
      (Int64(Long(kHeaderSize + I * 12 + 4)) + Long(kHeaderSize + I * 12 + 8) > Long(0)) then
      Exit;
  { colours are measured in XYZ }
  if Long(20) <> SignatureOf('XYZ ') then
    Exit;
  FToXYZD50 := Default(TSkMatrix3x3);
  IsGray := Long(16) = SignatureOf('GRAY');
  { one curve for all three, and only the white }
  if IsGray then
  begin
    { no colours, only brightness }
    Result := ReadCurve('kTRC', FCurves[0]);
    FCurves[1] := FCurves[0];
    FCurves[2] := FCurves[0];
    for I := 0 to 2 do
      FToXYZD50.Vals[I, I] := Fixed(68 + I * 4);
  end
  else
    { three curves, and three columns of the matrix }
    Result := (Long(16) = SignatureOf('RGB ')) and ReadCurve('rTRC', FCurves[0]) and ReadCurve('gTRC', FCurves[1]) and
      ReadCurve('bTRC', FCurves[2]) and ReadColumn('rXYZ', 0) and ReadColumn('gXYZ', 1) and ReadColumn('bXYZ', 2);
end;

function TSkIccProfile.LinearBytes: TSkLinearBytes;
var
  Channel, I: LongInt;
begin
  { how much light each byte stands for }
  for Channel := 0 to 2 do
    for I := 0 to 255 do
      Result[Channel, I] := FCurves[Channel].Evaluate(I * Single(1 / 255));
end;

{ True if nobody could see a difference to Space }
function TSkIccProfile.IsNearly(const Space: TSkColorSpace): Boolean;
begin
  Result := SkLookNearlyEqual(LinearBytes, FToXYZD50, Space.LinearBytes, Space.ToXYZD50);
end;

{ the space of this profile, for drawing }
function TSkIccProfile.ColorSpace: TSkColorSpace;
var
  Inverse: TSkTransferFunction;
  I, Channel: LongInt;
  X: Single;
  HasTable: Boolean;
begin
  { most are sRGB, or nearly }
  if IsNearly(TSkColorSpace.SRGB) then
    Exit(TSkColorSpace.SRGB);
  HasTable := False;
  { is there one formula for all three? }
  for Channel := 0 to 2 do
    HasTable := HasTable or (FCurves[Channel].Count > 0) or
      (CompareByte(FCurves[Channel].Parametric, FCurves[0].Parametric, SizeOf(TSkTransferFunction)) <> 0);
  { tables, too, count as those of sRGB if they are nearly the same, and other ones there is nothing better for: Convert
    is for them }
  Inverse := kSkTransferSRGB;
  { all three have the same formula }
  if not HasTable then
    Inverse := FCurves[0].Parametric;
  if not TSkColorSpace.MakeForImage(Inverse, FToXYZD50, Result) then
    Result := TSkColorSpace.SRGB;
end;

procedure TSkIccProfile.Convert(const Pixels: TSkPixmap; const Space: TSkColorSpace; Dst: TSkAlphaType);
var
  Linear: TSkLinearBytes;
  FromXYZD50, M: TSkMatrix3x3;
  Encode: TSkTransferFunction;
  Color: TSkVector3;
  Pixel: PSkPMColor;
  X, Y, I: LongInt;
  Alpha: Single;
  C: LongWord;
  Bytes: array[0..2] of LongWord;
begin
  { the other space has to have a way back }
  if not InvertMatrix(Space.ToXYZD50, FromXYZD50) then
    Exit;
  Linear := LinearBytes;
  { from the light of the one to that of the other, and then to bytes }
  M := ConcatMatrices(FromXYZD50, FToXYZD50);
  Encode := InvertTransferApproximate(Space.Transfer);
  for Y := 0 to Pixels.Height - 1 do
  begin
    Pixel := Pixels.Addr32(0, Y);
    { every pixel by itself }
    for X := 0 to Pixels.Width - 1 do
    begin
      C := Pixel^;
      Alpha := 1;
      { multiplied by alpha if that is wanted }
      if Dst = kSkPremul then
        Alpha := (C shr 24) * Single(1 / 255);
      { to light, and from there to the light of the target }
      Color := ApplyMatrix(M, TSkVector3.Create(Linear[0, Byte(C shr 16)], Linear[1, Byte(C shr 8)],
        Linear[2, Byte(C)]));
      { stored as bytes with the curve of the target }
      for I := 0 to 2 do
        Bytes[I] := Trunc(EnsureRange(EvaluateTransferApproximate(Encode, Color.Vals[I]) * Alpha, 0, 1) * 255 +
          Single(0.5));
      Pixel^ := C and $FF000000 or Bytes[0] shl 16 or Bytes[1] shl 8 or Bytes[2];
      Inc(Pixel);
    end;
  end;
end;

end.
