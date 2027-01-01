{ harfbuzz_unittest - tests of harfbuzz.*, with a font of boxes and what HarfBuzz
  itself makes of the texts. HarfBuzz's own tests for shaping, which need many
  fonts, are run by tools/harfbuzz_shape.py.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit harfbuzz_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, skrifa.font, harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.shaper, harfbuzz.shape,
  test_font, blaise.testing;

{ number, character, offsets and widths of each glyph }
function GlyphsOf(Buffer: THarfBuzzBuffer): string;
var I: LongInt;
begin
  Result := '';
  for I := 0 to Buffer.Len - 1 do
  begin
    if I > 0 then Result := Result + '|';
    with Buffer.Info[I], Buffer.Pos[I] do
      Result := Result + Format('%d,%d,%d,%d,%d,%d', [Codepoint, Cluster, XOffset, YOffset, XAdvance, YAdvance]);
  end;
end;

{ -kern, or smcp[1:3] }
function FeaturesOf(const Text: string): THbFeatures;
var Tag: string; Parts: TArray<string>; Value: LongWord;
begin
  Result := nil;
  if Text = '' then Exit;
  SetLength(Result, 1);
  Value := Ord(Text[1] <> '-');
  if Value = 0 then Tag := Copy(Text, 2, 4) else Tag := Copy(Text, 1, 4);
  Result[0] := HbFeature(HbTag(Tag), Value);
  if Pos('[', Text) = 0 then Exit;
  Parts := Copy(Text, 6, Length(Text) - 6).Split([':']);
  Result[0] := HbFeature(HbTag(Tag), Value, StrToInt(Parts[0]), StrToInt(Parts[1]));
end;

{ each case is what HarfBuzz itself made of it }
procedure Shape;
var
  Face: THbFace; Font: THbFont; Skrifa: TSkrifaFont; Buffer: THarfBuzzBuffer; I, J: LongInt; Parts: TArray<string>;
begin
  Skrifa := CreateTestFont;
  Face := THbFace.Create(Skrifa);
  Font := THbFont.Create(Face);
  Buffer := THarfBuzzBuffer.Create;
  for I := 0 to High(kShapingCases) do
    with kShapingCases[I] do
    begin
      Buffer.Reset;
      Parts := Text.Split([',']);
      for J := 0 to High(Parts) do Buffer.Add(StrToInt('$' + Parts[J]), J);
      if Direction = 'rtl' then Buffer.Direction := kHbRtl
      else if Direction = 'ttb' then Buffer.Direction := kHbTtb;
      if Language <> '' then Buffer.Language := HbLanguage(Language);
      Buffer.GuessSegmentProperties;
      Font.SetScale(Size, Size);
      HbShape(Font, Buffer, FeaturesOf(Features));
      EXPECT_EQ(Glyphs, GlyphsOf(Buffer), Text + ' ' + Features);
    end;
  Buffer.Free;
  Font.Free;
  Face.Free;
  Skrifa.Free;
end;

{ widths, places of accents, kerning and other glyphs, as the weight and width have it }
procedure ShapeVaried;
var
  Face: THbFace; Font: THbFont; Skrifa: TSkrifaFont; Buffer: THarfBuzzBuffer; I, J: LongInt; Parts: TArray<string>;
begin
  for I := 0 to High(kVariableShapingCases) do
  begin
    Skrifa := CreateVariableFont(kVariableShapingCases[I].Weight, kVariableShapingCases[I].Width);
    Face := THbFace.Create(Skrifa);
    Font := THbFont.Create(Face);
    Buffer := THarfBuzzBuffer.Create;
    Parts := kVariableShapingCases[I].Text.Split([',']);
    for J := 0 to High(Parts) do Buffer.Add(StrToInt('$' + Parts[J]), J);
    Buffer.GuessSegmentProperties;
    Font.SetScale(kVariableShapingCases[I].Size, kVariableShapingCases[I].Size);
    HbShape(Font, Buffer, nil);
    EXPECT_EQ(kVariableShapingCases[I].Expected, GlyphsOf(Buffer), IntToStr(I));
    Buffer.Free;
    Font.Free;
    Face.Free;
    Skrifa.Free;
  end;
end;

{ part of a text, with what stands around it }
procedure Utf16;
const
  { the last is half a pair }
  kText: array[0..6] of WideChar = ('a', #$D83D, #$DC68, 'b', 'c', #$DC00, 'd');
var Buffer: THarfBuzzBuffer;
begin
  Buffer := THarfBuzzBuffer.Create;
  Buffer.AddUtf16(@kText[0], 7, 1, 2);
  { two code units, but one character }
  EXPECT_EQ(1, Buffer.Len);
  EXPECT_EQ($1F468, Buffer.Info[0].Codepoint);
  EXPECT_EQ(1, Buffer.Info[0].Cluster);
  EXPECT_EQ(1, Buffer.ContextLen[0]);
  EXPECT_EQ(Ord('a'), Buffer.Context[0, 0]);
  EXPECT_EQ(4, Buffer.ContextLen[1]);
  EXPECT_EQ(Ord('b'), Buffer.Context[1, 0]);
  { the half pair becomes the sign for a wrong character }
  EXPECT_EQ($FFFD, Buffer.Context[1, 2]);
  Buffer.Reset;
  Buffer.AddUtf16(@kText[0], 7, 3, 4);
  EXPECT_EQ(4, Buffer.Len);
  EXPECT_EQ($FFFD, Buffer.Info[2].Codepoint);
  EXPECT_EQ(6, Buffer.Info[3].Cluster);
  { backwards }
  EXPECT_EQ(2, Buffer.ContextLen[0]);
  EXPECT_EQ($1F468, Buffer.Context[0, 0]);
  EXPECT_EQ(Ord('a'), Buffer.Context[0, 1]);
  Buffer.Free;
end;

{ one byte for each character }
procedure Latin1;
const kText: AnsiString = 'abcdefg'#233'hij';
var Buffer: THarfBuzzBuffer;
begin
  Buffer := THarfBuzzBuffer.Create;
  Buffer.AddLatin1(@kText[1], 11, 6, 2);
  EXPECT_EQ(2, Buffer.Len);
  EXPECT_EQ(233, Buffer.Info[1].Codepoint);
  EXPECT_EQ(7, Buffer.Info[1].Cluster);
  { no more than so many are kept }
  EXPECT_EQ(5, Buffer.ContextLen[0]);
  EXPECT_EQ(Ord('f'), Buffer.Context[0, 0]);
  EXPECT_EQ(3, Buffer.ContextLen[1]);
  Buffer.Free;
end;

{ joining letters look at what is around the text }
procedure Context;
const kText: array[0..2] of WideChar = (#$628, #$628, #$628);
var Face: THbFace; Font: THbFont; Skrifa: TSkrifaFont; Buffer: THarfBuzzBuffer;
begin
  Skrifa := CreateTestFont;
  Face := THbFace.Create(Skrifa);
  Font := THbFont.Create(Face);
  Buffer := THarfBuzzBuffer.Create;
  { only the one in the middle, but it must have the form that joins to both
    sides }
  Buffer.AddUtf16(@kText[0], 3, 1, 1);
  Buffer.GuessSegmentProperties;
  EXPECT_TRUE(Buffer.Direction = kHbRtl);
  HbShape(Font, Buffer, nil);
  EXPECT_EQ('38,1,0,0,320,0', GlyphsOf(Buffer));
  Buffer.Free;
  Font.Free;
  Face.Free;
  Skrifa.Free;
end;

procedure RegisterTests;
begin
  TEST('HarfBuzzTest', 'Shape', Shape);
  TEST('HarfBuzzTest', 'ShapeVaried', ShapeVaried);
  TEST('HarfBuzzTest', 'Utf16', Utf16);
  TEST('HarfBuzzTest', 'Latin1', Latin1);
  TEST('HarfBuzzTest', 'Context', Context);
end;

end.
