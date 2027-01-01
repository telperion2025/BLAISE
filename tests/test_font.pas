{ test_font - the font that the tests of skrifa.* and harfbuzz.* use, and what
  HarfBuzz makes of texts in it. Copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE. }
unit test_font;

{$mode delphi}{$H+}

interface

uses SysUtils, skrifa.font, skrifa.outline, skrifa.variations;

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
{ the points of Path as Expected has them }
function PointsOf(const Path: TGlyphPath): string;

implementation

uses skrifa.font_data;

{ a font that stands in the program, so that no file is needed }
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

{ the names that fonts use for weight and width }
function WeightAndWidth(Weight, Width: LongInt): TVariationSettings;
begin
  Result := [TVariationSetting.Create(FontTag('wght'), Weight), TVariationSetting.Create(FontTag('wdth'), Width)];
end;

function CreateVariableFont(Weight, Width: LongInt): TSkrifaFont;
begin
  Result := TSkrifaFont.Create(VariableFontBytes, 0, WeightAndWidth(Weight, Width));
end;

function PointsOf(const Path: TGlyphPath): string;
var P, I, OffCurve: LongInt;

  procedure Add(IsOnCurve: LongInt);
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + Format('%d,%d,%d', [Round(Path.Points[P].X * 64), Round(-Path.Points[P].Y * 64), IsOnCurve]);
    Inc(P);
  end;

begin
  { the end of a part has no point }
  Result := '';
  P := 0;
  for I := 0 to Path.VerbCount - 1 do
  begin
    if Path.Verbs[I] = TGlyphVerb.kClose then Continue;
    { how many points come before the one at the end }
    case Path.Verbs[I] of
      TGlyphVerb.kQuadTo: OffCurve := 1;
      TGlyphVerb.kCubicTo: OffCurve := 2;
    else
      OffCurve := 0;
    end;
    while OffCurve > 0 do
    begin
      Add(0);
      Dec(OffCurve);
    end;
    Add(1);
  end;
end;

end.
