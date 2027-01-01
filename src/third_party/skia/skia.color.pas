{ skia.color - a colour as four numbers. After include/core/SkColor.h and
  src/core/SkColor.cpp of the Skia that is in Chromium 150. Copyright 2006 The
  Android Open Source Project, Copyright 2006 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt. }
unit skia.color;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}

interface

type
  { $AARRGGBB, not multiplied by alpha }
  TSkColor = LongWord;

  { sRGB. From 0 to 1, but more or less is possible }
  TSkColor4f = record
    R, G, B, A: Single;
    constructor Create(ARed, AGreen, ABlue, AnAlpha: Single);
    class function FromSkColor(Color: TSkColor): TSkColor4f; static;
    function ToSkColor: TSkColor;
    { with the others multiplied by alpha, and back }
    function Premul: TSkColor4f;
    function Unpremul: TSkColor4f;
  end;

implementation

{ red, green and blue may be beyond 0 to 1 in other colour spaces }
constructor TSkColor4f.Create(ARed, AGreen, ABlue, AnAlpha: Single);
begin
  R := ARed;
  G := AGreen;
  B := ABlue;
  A := AnAlpha;
end;

{ a byte is divided by 255 }
class function TSkColor4f.FromSkColor(Color: TSkColor): TSkColor4f;
const
  kFactor: Single = 1 / 255;
begin
  Result.R := Single(Color shr 16 and 255) * kFactor;
  Result.G := Single(Color shr 8 and 255) * kFactor;
  Result.B := Single(Color and 255) * kFactor;
  Result.A := Single(Color shr 24) * kFactor;
end;

{ rounded to the nearest one }
function ToByte(Value: Single): LongWord;
begin
  Value := Value * Single(255) + Single(0.5);
  { no number is 0 }
  if not (Value > 0) then Exit(0);
  if Value >= 255 then Result := 255 else Result := Trunc(Value);
end;

function TSkColor4f.ToSkColor: TSkColor;
begin
  { in the order of the numbers in the type above }
  Result := ToByte(A) shl 24 or ToByte(R) shl 16 or ToByte(G) shl 8 or ToByte(B);
end;

function TSkColor4f.Premul: TSkColor4f;
begin
  Result := TSkColor4f.Create(R * A, G * A, B * A, A);
end;

function TSkColor4f.Unpremul: TSkColor4f;
var Factor: Single;
begin
  { nothing can be found out about a colour that is not seen }
  if A = 0 then Exit(TSkColor4f.Create(0, 0, 0, 0));
  Factor := Single(1) / A;
  Result := TSkColor4f.Create(R * Factor, G * Factor, B * Factor, A);
end;

end.
