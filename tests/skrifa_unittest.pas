{ skrifa_unittest - tests of skrifa.font, skrifa.outline, skrifa.variations and skia.font,
  with a font of boxes. Written for BLAISE: skrifa's own tests need fonts that can't be here.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit skrifa_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, skrifa.font_data, skrifa.font, skrifa.outline, skrifa.variations, skia.typeface, skia.font,
  base.memory.scoped_refptr, test_font, blaise.testing;

{ from characters to the numbers of the letters }
procedure Characters;
var Font: TSkrifaFont; Glyph: TGlyphID;
begin
  Font := CreateTestFont;
  EXPECT_TRUE(Font.IsValid);
  EXPECT_TRUE(Font.HasGlyphMap);
  EXPECT_FALSE(Font.IsSymbol);
  EXPECT_EQ(1000, Font.UnitsPerEm);
  EXPECT_EQ(2, Font.GlyphOf(Ord('A')));
  EXPECT_EQ(29, Font.GlyphOf($5B57));
  { over 64K, which only the big table has }
  EXPECT_EQ(30, Font.GlyphOf($1F468));
  { 0 means that the font has no such letter }
  EXPECT_EQ(0, Font.GlyphOf(Ord('Z')));
  EXPECT_EQ(0, Font.GlyphOf($10FFFF));
  { the font has no other shapes for a character }
  EXPECT_TRUE(Font.GlyphOfVariant(Ord('A'), $FE0F, Glyph) = kNoVariant);
  Font.Free;
end;

{ in the units of the font, and for a size }
procedure Widths;
var Font: TSkrifaFont;
begin
  Font := CreateTestFont;
  EXPECT_EQ(700, Font.AdvanceOf(2));
  EXPECT_EQ(20, Font.LeftSideBearing(2));
  EXPECT_DOUBLE_EQ(350, Font.AdvanceWidth(2, 500));
  Font.Free;
end;

{ lines above and below, and how high the letters are }
procedure Heights;
var Font: TSkrifaFont; M: TSkrifaMetrics;
begin
  Font := CreateTestFont;
  M := Font.Metrics(500);
  { those of hhea, as nothing says to use the typographic ones }
  EXPECT_DOUBLE_EQ(450, M.Ascent);
  EXPECT_DOUBLE_EQ(-125, M.Descent);
  EXPECT_DOUBLE_EQ(15, M.Leading);
  EXPECT_DOUBLE_EQ(230, M.XHeight);
  EXPECT_DOUBLE_EQ(350, M.CapHeight);
  EXPECT_TRUE(M.HasUnderline);
  EXPECT_DOUBLE_EQ(-50, M.UnderlineOffset);
  EXPECT_DOUBLE_EQ(30, M.UnderlineThickness);
  EXPECT_TRUE(M.HasStrikeout);
  EXPECT_DOUBLE_EQ(150, M.StrikeoutOffset);
  EXPECT_DOUBLE_EQ(25, M.StrikeoutThickness);
  Font.Free;
end;

{ the outline as text, so that it can be compared }
function TextOf(const Path: TGlyphPath): string;
const
  kNames: array[TGlyphVerb] of Char = ('M', 'L', 'Q', 'K', 'C', 'Z');
  kPoints: array[TGlyphVerb] of LongInt = (1, 1, 2, 2, 3, 0);
var I, J, P: LongInt;
begin
  Result := '';
  P := 0;
  for I := 0 to Path.VerbCount - 1 do
  begin
    Result := Result + kNames[Path.Verbs[I]];
    for J := 1 to kPoints[Path.Verbs[I]] do
    begin
      Result := Result + Format('%d,%d ', [Round(Path.Points[P].X), Round(Path.Points[P].Y)]);
      Inc(P);
    end;
  end;
end;

{ letters made of straight lines, of curves, and of other letters }
procedure Outlines;
var Font: TSkrifaFont; Path: TGlyphPath;

  function OutlineOf(Glyph: TGlyphID; Size: Single): string;
  begin
    if GlyphOutline(Font, Glyph, Size, Path) then Result := TextOf(Path) else Result := 'none';
  end;

begin
  { twice as large must be twice as far }
  Font := CreateTestFont;
  { y goes down }
  EXPECT_EQ('M20,10 L20,-700 L680,-700 L680,10 Z', OutlineOf(2, 1000));
  EXPECT_EQ('M40,20 L40,-1400 L1360,-1400 L1360,20 Z', OutlineOf(2, 2000));
  { a space }
  EXPECT_EQ('', OutlineOf(1, 1000));
  { no point is on the curve }
  EXPECT_EQ('M280,0 Q30,0 30,-250 Q30,-500 280,-500 Q530,-500 530,-250 Q530,0 280,0 Z',
    OutlineOf(Font.GlyphOf(Ord('o')), 1000));
  { of two others, one of them half as big }
  EXPECT_EQ('M280,0 Q30,0 30,-250 Q30,-500 280,-500 Q530,-500 530,-250 Q530,0 280,0 Z' +
    'M110,-515 L110,-870 L440,-870 L440,-515 Z', OutlineOf(Font.GlyphOf($F3), 1000));
  EXPECT_EQ('none', OutlineOf(9999, 1000));
  Font.Free;
end;

{ whatever is missing, nothing may go wrong }
procedure BrokenFonts;
var Bytes: TBytes; Font: TSkrifaFont; Size, Glyph: LongInt; Path: TGlyphPath; Valid: Boolean;
begin
  { no bytes at all }
  Font := TSkrifaFont.Create(nil);
  EXPECT_FALSE(Font.IsValid);
  EXPECT_EQ(0, Font.GlyphOf(65));
  Font.Free;
  Valid := True;
  Size := Length(kTestFont);
  while Size > 0 do
  begin
    { cut off at many lengths }
    Dec(Size, 37);
    if Size < 0 then Size := 0;
    SetLength(Bytes, Size);
    if Size > 0 then Move(kTestFont[0], Bytes[0], Size);
    Font := TSkrifaFont.Create(Bytes);
    Font.Metrics(16);
    for Glyph := 0 to 60 do
    begin
      GlyphOutline(Font, Glyph, 16, Path);
      Valid := Valid and (Font.AdvanceOf(Glyph) < 65536);
    end;
    Font.Free;
  end;
  EXPECT_TRUE(Valid);
end;

{ the settings as the font calculates with them: 16384 is as far as it goes }
function CoordsOf(Weight, Width: LongInt): string;
var Font: TSkrifaFont; Coord: SmallInt;
begin
  Font := CreateVariableFont(Weight, Width);
  Result := '';
  for Coord in Font.Coords do Result := Result + IntToStr(Coord) + ' ';
  Font.Free;
end;

{ what can be set in a font, and how far }
procedure Axes;
var Font: TSkrifaFont; Axis: TVariationAxis; Settings: TVariationSettings;
begin
  Font := CreateVariableFont(9999, 120);
  EXPECT_EQ(2, Length(Font.Axes.Axes));
  EXPECT_TRUE(Font.Axes.Find(FontTag('wght'), Axis));
  EXPECT_EQ(100 * 65536, Axis.Minimum);
  EXPECT_EQ(400 * 65536, Axis.Default_);
  EXPECT_EQ(900 * 65536, Axis.Maximum);
  EXPECT_FALSE(Font.Axes.Find(FontTag('slnt'), Axis));
  { no more than there is }
  EXPECT_DOUBLE_EQ(900, Font.Settings[0].Value);
  EXPECT_DOUBLE_EQ(120, Font.Settings[1].Value);
  { a name of the font for certain settings }
  EXPECT_EQ(1, Font.Axes.InstanceCount);
  Settings := Font.Axes.Instance(0);
  EXPECT_EQ(2, Length(Settings));
  EXPECT_DOUBLE_EQ(900, Settings[0].Value);
  EXPECT_DOUBLE_EQ(200, Settings[1].Value);
  EXPECT_TRUE(Font.Axes.Instance(1) = nil);
  Font.Free;
  { as without settings }
  EXPECT_EQ('', CoordsOf(400, 100));
  EXPECT_EQ('16384 0 ', CoordsOf(900, 100));
  EXPECT_EQ('-16384 -8192 ', CoordsOf(0, 75));
  { the line for the weight has a bend: half the way is 0.625 }
  EXPECT_EQ('10240 3277 ', CoordsOf(650, 120));
  EXPECT_EQ('5120 0 ', CoordsOf(525, 100));
  EXPECT_EQ('13312 0 ', CoordsOf(775, 100));
end;

{ the outlines for other weights and widths }
procedure VariedOutlines;
var Font: TSkrifaFont; I: LongInt; Path: TGlyphPath;
begin
  for I := 0 to High(kVariableOutlines) do
  begin
    Font := CreateVariableFont(kVariableOutlines[I].Weight, kVariableOutlines[I].Width);
    EXPECT_TRUE(GlyphOutline(Font, kVariableOutlines[I].Glyph, kVariableOutlines[I].Size, Path));
    EXPECT_EQ(kVariableOutlines[I].Expected, PointsOf(Path));
    Font.Free;
  end;
end;

{ heavier letters are wider too }
procedure VariedWidths;
var Font: TSkrifaFont; Bytes: TBytes; I: LongInt; HasTable: Boolean;
begin
  for HasTable := False to True do
  begin
    Bytes := VariableFontBytes;
    { with another name the table is not found, and the widths come from the outlines }
    if not HasTable then
      for I := 0 to High(Bytes) - 3 do
        if (Bytes[I] = Ord('H')) and (Bytes[I + 1] = Ord('V')) and (Bytes[I + 2] = Ord('A')) then Bytes[I] := Ord('X');
    Font := TSkrifaFont.Create(Bytes, 0, WeightAndWidth(900, 100));
    EXPECT_EQ(HasTable, Font.HasWidthVariations);
    EXPECT_EQ(700, Font.AdvanceOf(1));
    EXPECT_EQ(780, Font.VariedAdvanceOf(1));
    EXPECT_EQ(680, Font.VariedAdvanceOf(2));
    EXPECT_EQ(650, Font.VariedAdvanceOf(6));
    EXPECT_DOUBLE_EQ(390, Font.AdvanceWidth(1, 500));
    Font.Free;
  end;
end;

{ the heights depend on the weight as well }
procedure VariedHeights;
var Font: TSkrifaFont; M: TSkrifaMetrics;
begin
  Font := CreateVariableFont(900, 100);
  M := Font.Metrics(500);
  EXPECT_DOUBLE_EQ(460, M.Ascent);
  EXPECT_DOUBLE_EQ(-125, M.Descent);
  EXPECT_DOUBLE_EQ(252, M.XHeight);
  EXPECT_DOUBLE_EQ(350, M.CapHeight);
  EXPECT_DOUBLE_EQ(-57.5, M.UnderlineOffset);
  EXPECT_DOUBLE_EQ(45, M.UnderlineThickness);
  Font.Free;
end;

{ the font as Skia sees it }
procedure VariedTypeface;
var Face, Other, Same: scoped_refptr<TSkTypeface>;
begin
  Face.Assign(TSkTypeface.Create(VariableFontBytes));
  EXPECT_EQ(400, Face.Get.FontStyle.Weight);
  EXPECT_EQ(5, Face.Get.FontStyle.Width);
  { the same font, heavier and narrower }
  Other := Face.Get.Clone(WeightAndWidth(700, 50));
  EXPECT_TRUE(Other.Get <> Face.Get);
  EXPECT_TRUE(Other.Get.UniqueID <> Face.Get.UniqueID);
  EXPECT_EQ(700, Other.Get.FontStyle.Weight);
  EXPECT_EQ(1, Other.Get.FontStyle.Width);
  EXPECT_TRUE(Other.Get.IsBold);
  { what is not given stays }
  Same := Other.Get.Clone([TVariationSetting.Create(FontTag('wght'), 700)]);
  EXPECT_TRUE(Same.Get = Other.Get);
  Same := Other.Get.Clone([TVariationSetting.Create(FontTag('opsz'), 7)]);
  EXPECT_TRUE(Same.Get = Other.Get);
end;

{ to the last bit: it can decide how a tight bend of a small letter is drawn }
procedure WidthAddedForBold;
const
  kSizes: array[0..7] of Single = (8, 12, 13, 14, 16, 17.5, 36, 40);
  kExtra: array[0..7] of LongWord = ($3EAAAAAB, $3EF8E38F, $3F0587E7, $3F0E6B76, $3F1F9ADE, $3F2BF9AE, $3F900000, $3FA00000);
var Face: scoped_refptr<TSkTypeface>; Font: TSkFont; Extra: Single; I: LongInt;
begin
  Face.Assign(TSkTypeface.Create(VariableFontBytes));
  for I := 0 to High(kSizes) do
  begin
    Font := TSkFont.Create(Face.Get, kSizes[I]);
    { without bold there is nothing to add }
    EXPECT_EQ(0, Round(Font.ExtraWidth));
    Font.Embolden := True;
    Extra := Font.ExtraWidth;
    EXPECT_EQ(kExtra[I], PLongWord(@Extra)^);
  end;
end;

{ the same for a font that can be set }
procedure BrokenVariableFonts;
var Bytes, Part: TBytes; Font: TSkrifaFont; Size, Glyph, I: LongInt; Path: TGlyphPath; Valid: Boolean;
begin
  Bytes := VariableFontBytes;
  Valid := True;
  Size := Length(Bytes);
  while Size > 0 do
  begin
    Dec(Size, 7);
    if Size < 0 then Size := 0;
    { the end is missing, or one byte of it is another one }
    for I := 0 to 1 do
    begin
      if I = 0 then Part := Copy(Bytes, 0, Size)
      else
      begin
        Part := Copy(Bytes);
        Part[Size] := Part[Size] xor $FF;
      end;
      Font := TSkrifaFont.Create(Part, 0, WeightAndWidth(613, 133));
      Font.Metrics(16);
      for Glyph := 0 to 7 do
      begin
        GlyphOutline(Font, Glyph, 16, Path);
        Valid := Valid and (Font.AdvanceOf(Glyph) < 65536);
        Font.VariedAdvanceOf(Glyph);
      end;
      Font.Free;
    end;
  end;
  EXPECT_TRUE(Valid);
end;

procedure RegisterTests;
begin
  TEST('SkrifaTest', 'Axes', Axes);
  TEST('SkrifaTest', 'VariedOutlines', VariedOutlines);
  TEST('SkrifaTest', 'VariedWidths', VariedWidths);
  TEST('SkrifaTest', 'VariedHeights', VariedHeights);
  TEST('SkrifaTest', 'VariedTypeface', VariedTypeface);
  TEST('SkrifaTest', 'WidthAddedForBold', WidthAddedForBold);
  TEST('SkrifaTest', 'BrokenVariableFonts', BrokenVariableFonts);
  TEST('SkrifaTest', 'Characters', Characters);
  TEST('SkrifaTest', 'Widths', Widths);
  TEST('SkrifaTest', 'Heights', Heights);
  TEST('SkrifaTest', 'Outlines', Outlines);
  TEST('SkrifaTest', 'BrokenFonts', BrokenFonts);
end;

end.
