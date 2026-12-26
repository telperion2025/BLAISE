{ skrifa_cff_unittest - tests of skrifa.cff, with three small fonts and what
  FreeType draws for them. Written for BLAISE: skrifa's own tests need fonts that can't be here.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit skrifa_cff_unittest;

{$mode delphi}{$H+}

interface

uses SysUtils;

procedure RegisterTests;
{ a font of which the weight can be set, and which has names for the weights 200, 400 and 700 }
function VariedCffFontBytes: TBytes;

implementation

uses skrifa.font_data, skrifa.font, skrifa.outline, skrifa.variations, test_font, blaise.testing;

type
  { the points as in TVariableCase }
  TCffCase = record
    Font, Glyph, Weight, Size: LongInt;
    Expected: string;
  end;

const
{$I cff_font_data.inc}

function BytesOf(const Data: array of Byte): TBytes;
begin
  SetLength(Result, Length(Data));
  Move(Data[0], Result[0], Length(Data));
end;

function VariedCffFontBytes: TBytes;
begin
  Result := BytesOf(kVariedCffFont);
end;

function FontBytes(Font: LongInt): TBytes;
begin
  case Font of
    0: Result := BytesOf(kNamedCffFont);
    1: Result := BytesOf(kCidCffFont);
  else
    Result := VariedCffFontBytes;
  end;
end;

function CreateFont(const Bytes: TBytes; Weight: LongInt): TSkrifaFont;
begin
  if Weight = 0 then Exit(TSkrifaFont.Create(Bytes));
  Result := TSkrifaFont.Create(Bytes, 0, [TVariationSetting.Create(FontTag('wght'), Weight)]);
end;

procedure Outlines;
var Font: TSkrifaFont; I: LongInt; Path: TGlyphPath;
begin
  for I := 0 to High(kCffOutlines) do
  begin
    Font := CreateFont(FontBytes(kCffOutlines[I].Font), kCffOutlines[I].Weight);
    EXPECT_TRUE(GlyphOutline(Font, kCffOutlines[I].Glyph, kCffOutlines[I].Size, Path),
      Format('font %d glyph %d', [kCffOutlines[I].Font, kCffOutlines[I].Glyph]));
    EXPECT_EQ(kCffOutlines[I].Expected, PointsOf(Path));
    Font.Free;
  end;
end;

procedure NoSuchGlyph;
var Font: TSkrifaFont; Path: TGlyphPath;
begin
  Font := CreateFont(FontBytes(0), 0);
  EXPECT_FALSE(GlyphOutline(Font, High(kCffOutlines), 16, Path));
  EXPECT_EQ(0, Path.VerbCount);
  Font.Free;
end;

procedure BrokenFonts;
var Bytes, Part: TBytes; Font: TSkrifaFont; Which, Size, Glyph, I, Drawn: LongInt; Path: TGlyphPath;
begin
  for Which := 0 to 2 do
  begin
    Bytes := FontBytes(Which);
    Drawn := 0;
    for Size := 0 to High(Bytes) do
      { the end is missing, or one byte of it is another one }
      for I := 0 to 1 do
      begin
        if I = 0 then Part := Copy(Bytes, 0, Size)
        else
        begin
          Part := Copy(Bytes);
          Part[Size] := Part[Size] xor $FF;
        end;
        Font := CreateFont(Part, Ord(Which = 2) * 613);
        for Glyph := 0 to 15 do
          if GlyphOutline(Font, Glyph, 16, Path) then Inc(Drawn)
          else EXPECT_EQ(0, Path.VerbCount);
        Font.Free;
      end;
    EXPECT_TRUE(Drawn > Length(Bytes));
  end;
end;

procedure RegisterTests;
begin
  TEST('SkrifaCffTest', 'Outlines', Outlines);
  TEST('SkrifaCffTest', 'NoSuchGlyph', NoSuchGlyph);
  TEST('SkrifaCffTest', 'BrokenFonts', BrokenFonts);
end;

end.
