{ test_font - the font that the tests of skrifa.* and harfbuzz.* use, and what
  HarfBuzz makes of texts in it. Copyright (c) 2026 telperion2025. BSD licence,
  see LICENSE. }
unit test_font;

{$mode delphi}{$H+}

interface

uses SysUtils, skrifa.font, skrifa.variations;

type
  { the characters in hexadecimal; for each glyph its number, cluster, offsets and advances }
  TShapingCase = record
    Text, Direction, Language: string;
    Size: LongInt;
    Features, Glyphs: string;
  end;

  { the same for a font of which the weight and width can be set. Of a glyph Expected has the points as FreeType gives
    them: x and y in 64ths of a pixel, and 1 if the point is on the curve }
  TVariableCase = record
    Text: string;
    Glyph, Weight, Width, Size: LongInt;
    Expected: string;
  end;

const
{$I font_data.inc}

function CreateTestFont: TSkrifaFont;
function VariableFontBytes: TBytes;
function CreateVariableFont(Weight, Width: LongInt): TSkrifaFont;
function WeightAndWidth(Weight, Width: LongInt): TVariationSettings;

implementation

uses skrifa.font_data;

function CreateTestFont: TSkrifaFont;
var Bytes: TBytes;
begin
  SetLength(Bytes, Length(kTestFont));
  Move(kTestFont[0], Bytes[0], Length(kTestFont));
  Result := TSkrifaFont.Create(Bytes);
end;

function VariableFontBytes: TBytes;
begin
  SetLength(Result, Length(kVariableFont));
  Move(kVariableFont[0], Result[0], Length(kVariableFont));
end;

function WeightAndWidth(Weight, Width: LongInt): TVariationSettings;
begin
  Result := [TVariationSetting.Create(FontTag('wght'), Weight), TVariationSetting.Create(FontTag('wdth'), Width)];
end;

function CreateVariableFont(Weight, Width: LongInt): TSkrifaFont;
begin
  Result := TSkrifaFont.Create(VariableFontBytes, 0, WeightAndWidth(Weight, Width));
end;

end.
