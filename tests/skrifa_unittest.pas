{ skrifa_unittest - tests of skrifa.font and skrifa.outline, with a font of
  boxes. Written for BLAISE: skrifa's own tests need fonts that can't be here.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit skrifa_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, skrifa.font, skrifa.outline, test_font, blaise.testing;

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
  EXPECT_EQ(0, Font.GlyphOf(Ord('Z')));
  EXPECT_EQ(0, Font.GlyphOf($10FFFF));
  EXPECT_TRUE(Font.GlyphOfVariant(Ord('A'), $FE0F, Glyph) = kNoVariant);
  Font.Free;
end;

procedure Widths;
var Font: TSkrifaFont;
begin
  Font := CreateTestFont;
  EXPECT_EQ(700, Font.AdvanceOf(2));
  EXPECT_EQ(20, Font.LeftSideBearing(2));
  EXPECT_DOUBLE_EQ(350, Font.AdvanceWidth(2, 500));
  Font.Free;
end;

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

procedure Outlines;
var Font: TSkrifaFont; Path: TGlyphPath;

  function OutlineOf(Glyph: TGlyphID; Size: Single): string;
  begin
    if GlyphOutline(Font, Glyph, Size, Path) then Result := TextOf(Path) else Result := 'none';
  end;

begin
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
  Font := TSkrifaFont.Create(nil);
  EXPECT_FALSE(Font.IsValid);
  EXPECT_EQ(0, Font.GlyphOf(65));
  Font.Free;
  Valid := True;
  Size := Length(kTestFont);
  while Size > 0 do
  begin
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

procedure RegisterTests;
begin
  TEST('SkrifaTest', 'Characters', Characters);
  TEST('SkrifaTest', 'Widths', Widths);
  TEST('SkrifaTest', 'Heights', Heights);
  TEST('SkrifaTest', 'Outlines', Outlines);
  TEST('SkrifaTest', 'BrokenFonts', BrokenFonts);
end;

end.
