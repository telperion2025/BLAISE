{ skia.color_space - which colours three numbers stand for, and how to get from one space
  to another. After src/core/SkColorSpace.cpp and SkColorSpaceXformSteps.cpp of the Skia
  that is in Chromium 150. Copyright 2016 Google Inc., Copyright 2018 Google Inc. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here: no PQ and HLG, which are for films. }
unit skia.color_space;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.raster_pipeline, skia.skcms;

type
  TSkColorSpace = record
    Transfer: TSkTransferFunction;
    ToXYZD50: TSkMatrix3x3;
    class function Create(const ATransfer: TSkTransferFunction;
      const AToXYZD50: TSkMatrix3x3): TSkColorSpace; static;
    class function SRGB: TSkColorSpace; static;
    class function SRGBLinear: TSkColorSpace; static;
    function HasSameTransfer(const Other: TSkColorSpace): Boolean;
    function HasSameGamut(const Other: TSkColorSpace): Boolean;
  end;

  { of a colour: is it multiplied by alpha }
  TSkAlphaType = (kSkUnpremul, kSkPremul);

{ steps from colours of one space to those of another }
procedure SkAppendColorSpaceSteps(var P: TSkRasterPipeline; const Src: TSkColorSpace;
  SrcAlpha: TSkAlphaType; const Dst: TSkColorSpace; DstAlpha: TSkAlphaType);

implementation

uses skia.color;

class function TSkColorSpace.Create(const ATransfer: TSkTransferFunction;
  const AToXYZD50: TSkMatrix3x3): TSkColorSpace;
begin
  Result.Transfer := ATransfer;
  Result.ToXYZD50 := AToXYZD50;
end;

class function TSkColorSpace.SRGB: TSkColorSpace;
begin
  Result := Create(kSkTransferSRGB, kSkGamutSRGB);
end;

class function TSkColorSpace.SRGBLinear: TSkColorSpace;
begin
  Result := Create(kSkTransferLinear, kSkGamutSRGB);
end;

function TSkColorSpace.HasSameTransfer(const Other: TSkColorSpace): Boolean;
begin
  Result := CompareByte(Transfer, Other.Transfer, SizeOf(Transfer)) = 0;
end;

function TSkColorSpace.HasSameGamut(const Other: TSkColorSpace): Boolean;
begin
  Result := CompareByte(ToXYZD50, Other.ToXYZD50, SizeOf(ToXYZD50)) = 0;
end;

function IsLinear(const T: TSkTransferFunction): Boolean;
begin
  Result := CompareByte(T, kSkTransferLinear, SizeOf(T)) = 0;
end;

procedure SkAppendColorSpaceSteps(var P: TSkRasterPipeline; const Src: TSkColorSpace;
  SrcAlpha: TSkAlphaType; const Dst: TSkColorSpace; DstAlpha: TSkAlphaType);
var
  Unpremul, Linearize, ChangeGamut, Encode, Premul: Boolean;
  FromXYZD50, M: TSkMatrix3x3; Numbers: PSingle; Row, Column: LongInt;
begin
  Linearize := not IsLinear(Src.Transfer);
  Encode := not IsLinear(Dst.Transfer);
  Unpremul := SrcAlpha = kSkPremul;
  Premul := DstAlpha = kSkPremul;
  ChangeGamut := not Src.HasSameGamut(Dst);
  if Linearize and Encode and not ChangeGamut and Src.HasSameTransfer(Dst) then
  begin
    Linearize := False;
    Encode := False;
  end;
  if Unpremul and Premul and not Linearize and not Encode then
  begin
    Unpremul := False;
    Premul := False;
  end;
  if Unpremul then P.Append(TSkPipelineOp.Unpremul);
  if Linearize then P.AppendTransferFunction(Src.Transfer);
  if ChangeGamut then
  begin
    if not InvertMatrix(Dst.ToXYZD50, FromXYZD50) then InvertMatrix(kSkGamutSRGB, FromXYZD50);
    M := ConcatMatrices(FromXYZD50, Src.ToXYZD50);
    Numbers := P.Arena.AllocSingles(9);
    for Row := 0 to 2 do
      for Column := 0 to 2 do Numbers[Column * 3 + Row] := M.Vals[Row, Column];
    P.Append(TSkPipelineOp.Matrix3x3, Numbers);
  end;
  if Encode then P.AppendTransferFunction(InvertTransferApproximate(Dst.Transfer));
  if Premul then P.Append(TSkPipelineOp.Premul);
end;

end.
