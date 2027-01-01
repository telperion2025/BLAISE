{ skrifa_bitmap_unittest - tests of skrifa.bitmap. After those in skrifa 0.42.1's src/bitmap.rs and read-fonts 0.39.2's
  src/tables/cbdt.rs and sbix.rs; their fonts can't be here, so these make small ones, with pictures that are only the
  beginning of a PNG. Copyright 2022-2025 the Fontations project. Pascal version copyright (c) 2026 Andrew Christison.
  MIT licence, see licences/fontations.txt. }
unit skrifa_bitmap_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, skrifa.bitmap, skrifa.font, blaise.testing;

const
  { how many letters the fonts have }
  kGlyphCount = 40;

{ numbers as fonts write them, with the highest byte first }
function U8(N: LongInt): RawByteString;
begin
  Result := AnsiChar(N and 255);
end;

function U16(N: LongInt): RawByteString;
begin
  Result := U8(N shr 8) + U8(N);
end;

function U32(N: LongInt): RawByteString;
begin
  Result := U16(N shr 16) + U16(N);
end;

{ only the beginning of a PNG, which says how large it is }
function PictureOf(Width, Height: LongInt): RawByteString;
begin
  Result := U32(LongInt($89504E47)) + U32($0D0A1A0A) + U32(13) + 'IHDR' + U32(Width) + U32(Height);
end;

{ puts the tables together to a font, with the two that each font needs }
function FontWith(const Names: array of RawByteString; const Tables: array of RawByteString): TSkrifaFont;
var
  Text, Directory: RawByteString;
  I, Offset: LongInt;
  Bytes: TBytes;

  procedure Add(const Name, Table: RawByteString);
  begin
    Directory := Directory + Name + U32(0) + U32(Offset + Length(Text)) + U32(Length(Table));
    Text := Text + Table;
  end;

begin
  Text := '';
  Directory := '';
  { the tables lie behind the directory }
  Offset := 12 + 16 * (Length(Names) + 2);
  { how many units a letter is high }
  Add('head', StringOfChar(AnsiChar(#0), 18) + U16(1000) + StringOfChar(AnsiChar(#0), 34));
  Add('maxp', U32($10000) + U16(kGlyphCount));
  for I := 0 to High(Names) do
    Add(Names[I], Tables[I]);
  Text := U32($10000) + U16(Length(Names) + 2) + U32(0) + U16(0) + Directory + Text;
  SetLength(Bytes, Length(Text));
  Move(Text[1], Bytes[0], Length(Text));
  Result := TSkrifaFont.Create(Bytes);
end;

{ one size, whose ranges are at Start }
function OneSize(Start, ListSize, First, Last, Ppem: LongInt): RawByteString;
begin
  Result := U32(Start) + U32(ListSize) + U32(1) + U32(0) + StringOfChar(AnsiChar(#0), 24) + U16(First) + U16(Last) +
    U8(Ppem) + U8(Ppem) + U8(32) + U8(1);
end;

{ one range, whose index has the format Index and whose pictures have the format Image }
function ListOf(First, Last, Index, Image, Offset: LongInt; const More: RawByteString): RawByteString;
begin
  Result := U16(First) + U16(Last) + U32(8) + U16(Index) + U16(Image) + U32(Offset) + More;
end;

const
  { height 7, width 5, 1 and -2 away, 9 to the next }
  kSmall = #7#5#1#254#9;
  kBig = #7#5#1#254#9#0#0#0;

{ a font with pictures for several sizes }
function CbdtFont(const Lists: array of RawByteString; const Firsts, Lasts, Ppems: array of LongInt;
  const Data: RawByteString): TSkrifaFont;
var
  Sizes, All: RawByteString;
  I: LongInt;
begin
  Sizes := '';
  All := '';
  for I := 0 to High(Lists) do
  begin
    Sizes := Sizes + OneSize(8 + 48 * Length(Lists) + Length(All), Length(Lists[I]), Firsts[I], Lasts[I], Ppems[I]);
    All := All + Lists[I];
  end;
  Result := FontWith(['CBLC', 'CBDT'], [U32($30000) + U32(Length(Lists)) + Sizes + All, U32($30000) + Data]);
end;

{ each kind of index, and that glyph Missing isn't there while Glyph is }
procedure CheckIndex(const List, Data: RawByteString; First, Last, Glyph, Missing: LongInt);
var
  Font: TSkrifaFont;
  Bitmap: TGlyphBitmap;
begin
  { with pictures that are 20 pixels high }
  Font := CbdtFont([List], [First], [Last], [20], Data);
  EXPECT_TRUE(HasGlyphBitmap(Font, Glyph));
  EXPECT_FALSE(HasGlyphBitmap(Font, Missing));
  EXPECT_FALSE(FindGlyphBitmap(Font, Missing, 20, Bitmap));
  EXPECT_FALSE(FindGlyphBitmap(Font, Last + 1, 20, Bitmap));
  EXPECT_TRUE(FindGlyphBitmap(Font, Glyph, 20, Bitmap));
  { all of these come from the numbers in front of the picture }
  EXPECT_EQ(5, Bitmap.Width);
  EXPECT_EQ(7, Bitmap.Height);
  EXPECT_DOUBLE_EQ(1, Bitmap.InnerBearingX);
  EXPECT_DOUBLE_EQ(-2, Bitmap.InnerBearingY);
  EXPECT_DOUBLE_EQ(0, Bitmap.BearingX);
  EXPECT_TRUE(Bitmap.HasAdvance);
  EXPECT_DOUBLE_EQ(9, Bitmap.Advance);
  EXPECT_DOUBLE_EQ(20, Bitmap.Ppem);
  EXPECT_FALSE(Bitmap.IsFromBottom);
  Font.Free;
end;

procedure IndexFormats;
var
  Picture, Data: RawByteString;
  N: LongInt;
begin
  Picture := U32(24) + PictureOf(5, 7);
  Data := RawByteString(kSmall) + Picture;
  N := Length(Data);
  { 1: offsets of 32 bits. The second glyph has none }
  CheckIndex(ListOf(3, 5, 1, 17, 4, U32(0) + U32(N) + U32(N) + U32(2 * N)), Data + Data, 3, 5, 5, 4);
  { 3: of 16 bits }
  CheckIndex(ListOf(3, 5, 3, 17, 4, U16(0) + U16(N) + U16(N) + U16(2 * N)), Data + Data, 3, 5, 5, 4);
  { 4: only some glyphs, each with its offset }
  CheckIndex(ListOf(3, 9, 4, 17, 4, U32(2) + U16(3) + U16(0) + U16(9) + U16(N) + U16(0) + U16(2 * N)), Data + Data,
    3, 9, 9, 5);
  { 2 and 5: all as big, and the numbers in front of the list }
  N := Length(Picture);
  CheckIndex(ListOf(3, 5, 2, 19, 4, U32(N) + RawByteString(kBig)), Picture + Picture + Picture, 3, 5, 5, 2);
  CheckIndex(ListOf(3, 9, 5, 19, 4, U32(N) + RawByteString(kBig) + U32(2) + U16(4) + U16(9)), Picture + Picture, 3, 9,
    9, 5);
  { big numbers in front of the picture }
  Data := RawByteString(kBig) + Picture;
  CheckIndex(ListOf(3, 3, 1, 18, 4, U32(0) + U32(Length(Data))), Data, 3, 3, 3, 2);
end;

{ the next larger size is taken, or else the largest }
procedure GlyphSelection;
var
  Font: TSkrifaFont;
  List, Data: RawByteString;

  function PpemFor(Size: Single): LongInt;
  var
    Bitmap: TGlyphBitmap;
  begin
    EXPECT_TRUE(FindGlyphBitmap(Font, 2, Size, Bitmap));
    Result := Round(Bitmap.Ppem);
  end;

begin
  Data := RawByteString(kSmall) + U32(24) + PictureOf(5, 7);
  List := ListOf(2, 2, 1, 17, 4, U32(0) + U32(Length(Data)));
  Font := CbdtFont([List, List, List], [2, 2, 2], [2, 2, 2], [16, 64, 128], Data);
  EXPECT_EQ(16, PpemFor(12));
  EXPECT_EQ(16, PpemFor(16));
  EXPECT_EQ(64, PpemFor(17));
  EXPECT_EQ(64, PpemFor(60));
  EXPECT_EQ(128, PpemFor(65));
  EXPECT_EQ(128, PpemFor(500));
  Font.Free;
end;

{ pictures as Apple's fonts have them }
procedure SbixGlyphMetrics;
var
  Font: TSkrifaFont;
  Bitmap: TGlyphBitmap;
  Strike, Data: RawByteString;
  I: LongInt;
begin
  Data := U16(4) + U16(-27) + 'png ' + PictureOf(30, 40);
  Strike := U16(109) + U16(72);
  { only letter 7 has a picture; the others begin where they end }
  for I := 0 to kGlyphCount do
    if I <= 7 then
      Strike := Strike + U32(4 + 4 * (kGlyphCount + 1))
    else
      Strike := Strike + U32(4 + 4 * (kGlyphCount + 1) + Length(Data));
  Font := FontWith(['sbix'], [U16(1) + U16(1) + U32(1) + U32(12) + Strike + Data]);
  EXPECT_FALSE(HasGlyphBitmap(Font, 6));
  EXPECT_FALSE(HasGlyphBitmap(Font, 8));
  EXPECT_FALSE(HasGlyphBitmap(Font, 500));
  { there is only one size, so it is taken for all }
  EXPECT_TRUE(FindGlyphBitmap(Font, 7, 16, Bitmap));
  EXPECT_DOUBLE_EQ(109, Bitmap.Ppem);
  EXPECT_DOUBLE_EQ(0, Bitmap.BearingX);
  EXPECT_DOUBLE_EQ(0, Bitmap.BearingY);
  EXPECT_DOUBLE_EQ(4, Bitmap.InnerBearingX);
  EXPECT_DOUBLE_EQ(-27, Bitmap.InnerBearingY);
  EXPECT_EQ(30, Bitmap.Width);
  EXPECT_EQ(40, Bitmap.Height);
  EXPECT_FALSE(Bitmap.HasAdvance);
  { their place is counted from below }
  EXPECT_TRUE(Bitmap.IsFromBottom);
  Font.Free;
end;

{ whatever is missing, nothing may go wrong }
procedure BrokenTables;
var
  Font: TSkrifaFont;
  Bitmap: TGlyphBitmap;
  Cblc, Data: RawByteString;
  Size, Found: LongInt;
begin
  Data := RawByteString(kSmall) + U32(24) + PictureOf(5, 7);
  Cblc := U32($30000) + U32(1) + OneSize(56, 24, 2, 2, 20) + ListOf(2, 2, 1, 17, 4, U32(0) + U32(Length(Data)));
  Data := U32($30000) + Data;
  Found := 0;
  { cuts the index off at each length }
  for Size := 1 to Length(Cblc) do
  begin
    Font := FontWith(['CBLC', 'CBDT'], [Copy(Cblc, 1, Size), Data]);
    Inc(Found, Ord(FindGlyphBitmap(Font, 2, 20, Bitmap)));
    Font.Free;
  end;
  EXPECT_TRUE(Found >= 1);
  { and then the pictures }
  for Size := 1 to Length(Data) - 1 do
  begin
    Font := FontWith(['CBLC', 'CBDT'], [Cblc, Copy(Data, 1, Size)]);
    EXPECT_FALSE(FindGlyphBitmap(Font, 2, 20, Bitmap));
    Font.Free;
  end;
end;

procedure RegisterTests;
begin
  TEST('SkrifaBitmapTest', 'IndexFormats', IndexFormats);
  TEST('SkrifaBitmapTest', 'GlyphSelection', GlyphSelection);
  TEST('SkrifaBitmapTest', 'SbixGlyphMetrics', SbixGlyphMetrics);
  TEST('SkrifaBitmapTest', 'BrokenTables', BrokenTables);
end;

end.
