{ skrifa.bitmap - glyphs that are pictures, such as emoji: the tables CBLC and CBDT, or sbix. After read-fonts 0.39.2's
  src/tables/bitmap.rs, cbdt.rs and sbix.rs, which Chromium 150 has, and its Skia's
  src/ports/fontations/src/bitmap.rs.
  Copyright 2022-2025 the Fontations project,
    Copyright 2023 Google LLC. Pascal version copyright (c) 2026 Andrew Christison.
  MIT licence, see licences/fontations.txt; BSD licence for the last, see licences/skia.txt.

  What is different here:
  - Only pictures in the PNG format, and not those that are masks for one colour. }
unit skrifa.bitmap;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses skrifa.font, skrifa.font_data;

type
  TGlyphBitmap = record
    Png: TFontData;
    { from the origin of the glyph to that of its picture, in units of the font; y goes up }
    BearingX, BearingY: Single;
    { and from there on, in pixels of the picture }
    InnerBearingX, InnerBearingY: Single;
    { the pixels in an em }
    Ppem: Single;
    { to the next glyph, in pixels of the picture. If HasAdvance is False it is that of the font }
    Advance: Single;
    HasAdvance: Boolean;
    { the origin is the lower left corner of the picture, and not the upper one }
    IsFromBottom: Boolean;
    { of the picture, 0 if it is broken }
    Width, Height: LongInt;
  end;

{ is the glyph a picture? }
function HasGlyphBitmap(Font: TSkrifaFont; Glyph: TGlyphID): Boolean;
{ the one to be drawn if an em is to be Size pixels }
function FindGlyphBitmap(Font: TSkrifaFont; Glyph: TGlyphID; Size: Single; out Bitmap: TGlyphBitmap): Boolean;

implementation

uses skrifa.outline;

type
  TBitmapLocation = record
    Format: Word;
    Offset, Size: SizeInt;
    { of the big kind, for all glyphs of a range }
    Metrics: TFontData;
  end;

const
  { a size in CBLC has this many bytes }
  kBitmapSizeLength = 48;

{ is size Entry better than Best, if Size is wanted? The nearest that is larger, or if there is none, the largest }
function IsBetter(Entry, Best, Size: Single): Boolean;
begin
  Result := (Entry >= Size) and (Entry < Best) or (Best < Size) and (Entry > Best);
end;

{ ---- CBLC and CBDT ----------------------------------------------------------------- }

{ Table is one of the kinds of tables that say where the glyphs of a range are }
function LocationIn(const Table: TFontData; Glyph, First: LongInt; out Where: TBitmapLocation): Boolean;
var
  I, Index, Start, Stop: LongInt;
  Low_, High_, Middle: LongInt;

  { the place of a glyph from two offsets, that where it begins and that where the next does }
  function Span(A, B: Int64): Boolean;
  begin
    Where.Offset := Where.Offset + A;
    Where.Size := B - A;
    Result := B >= A;
  end;

  { of pairs or single numbers from At on }
  function IndexOf(At, Count, Step: LongInt): LongInt;
  begin
    Low_ := 0;
    High_ := Count - 1;
    while Low_ <= High_ do
    begin
      Middle := (Low_ + High_) div 2;
      I := Table.U16(At + Middle * Step);
      if I = Glyph then
        Exit(Middle);
      if I < Glyph then
        Low_ := Middle + 1
      else
        High_ := Middle - 1;
    end;
    Result := -1;
  end;

begin
  Result := False;
  Where := Default(TBitmapLocation);
  { the header has the kind of table, the kind of picture, and where the data begin }
  if not Table.Has(0, 8) then
    Exit;
  Where.Format := Table.U16(2);
  Where.Offset := Table.U32(4);
  Index := Glyph - First;
  { there are five ways to write down the places }
  case Table.U16(0) of
    { an offset of 4 bytes for each glyph }
    1:
      if Table.Has(8 + Index * 4, 8) then
        Result := Span(Table.U32(8 + Index * 4), Table.U32(12 + Index * 4));
    { all pictures have the same size, so there are no offsets }
    2:
      if Table.Has(8, 12) then
      begin
        Where.Metrics := Table.Slice(12, 8);
        Where.Size := Table.U32(8);
        Where.Offset := Where.Offset + SizeInt(Index) * Where.Size;
        Result := True;
      end;
    { an offset of 2 bytes for each glyph }
    3:
      if Table.Has(8 + Index * 2, 4) then
        Result := Span(Table.U16(8 + Index * 2), Table.U16(10 + Index * 2));
    { only some glyphs of the range, each with its number and an offset }
    4:
      if Table.Has(8, 4) and (Table.U32(8) <= 65536) and Table.Has(12, SizeInt(Table.U32(8) + 1) * 4) then
      begin
        Index := IndexOf(12, Table.U32(8) + 1, 4);
        if (Index < 0) or (Index >= LongInt(Table.U32(8))) then
          Exit;
        Start := Table.U16(14 + Index * 4);
        Stop := Table.U16(18 + Index * 4);
        Result := Span(Start, Stop);
      end;
    { only some glyphs, whose pictures have the same size }
    5:
      if Table.Has(8, 16) and (Table.U32(20) <= 65536) and Table.Has(24, SizeInt(Table.U32(20)) * 2) then
      begin
        Index := IndexOf(24, Table.U32(20), 2);
        if Index < 0 then
          Exit;
        Where.Metrics := Table.Slice(12, 8);
        Where.Size := Table.U32(8);
        Where.Offset := Where.Offset + SizeInt(Index) * Where.Size;
        Result := True;
      end;
  end;
end;

function Locate(const Cblc: TFontData; Strike: LongInt; Glyph: TGlyphID; out Where: TBitmapLocation): Boolean;
var
  Size, List, Item: TFontData;
  I: LongInt;
begin
  Result := False;
  { one size of the pictures, with the first and the last glyph it has }
  Size := Cblc.Slice(8 + SizeInt(Strike) * kBitmapSizeLength, kBitmapSizeLength);
  if Size.IsEmpty or (Glyph < Size.U16(40)) or (Glyph > Size.U16(42)) then
    Exit;
  { the list of ranges of glyphs }
  List := Cblc.Slice(Size.U32(0), Size.U32(4));
  for I := 0 to LongInt(Size.U32(8)) - 1 do
  begin
    Item := List.Slice(SizeInt(I) * 8, 8);
    if Item.IsEmpty then
      Exit;
    { the range that has the glyph }
    if (Glyph >= Item.U16(0)) and (Glyph <= Item.U16(2)) then
      Exit(LocationIn(List.From(Item.U32(4)), Glyph, Item.U16(0), Where));
  end;
end;

function FindInCbdt(Font: TSkrifaFont; Glyph: TGlyphID; HasSize: Boolean; Size: Single;
  out Bitmap: TGlyphBitmap): Boolean;
var
  Cblc, Data, Metrics: TFontData;
  Best, I: LongInt;
  Where: TBitmapLocation;

  { the pixels in an em, for one of the sizes }
  function PpemOf(Strike: LongInt): LongInt;
  begin
    Result := Cblc.U8(8 + SizeInt(Strike) * kBitmapSizeLength + 45);
  end;

begin
  Result := False;
  Bitmap := Default(TGlyphBitmap);
  { the first size, or the one that fits best }
  Cblc := Font.Cblc;
  if Cblc.IsEmpty or Font.Cbdt.IsEmpty or not Cblc.Has(0, 8 + kBitmapSizeLength) then
    Exit;
  Best := 0;
  if HasSize then
    for I := 1 to LongInt(Cblc.U32(4)) - 1 do
    begin
      if not Cblc.Has(8 + SizeInt(I) * kBitmapSizeLength, kBitmapSizeLength) then
        Break;
      if IsBetter(PpemOf(I), PpemOf(Best), Size) then
        Best := I;
    end;
  { a glyph that has no picture in this size }
  if not Locate(Cblc, Best, Glyph, Where) then
    Exit;
  Data := Font.Cbdt.Slice(Where.Offset, Where.Size);
  { small ones: height, width, bearings and advance; big ones have the same first }
  case Where.Format of
    17:
      begin
        { small measures stand before the picture }
        Metrics := Data.Slice(0, 5);
        Data := Data.From(5);
      end;
    18:
      begin
        { big measures stand before it }
        Metrics := Data.Slice(0, 8);
        Data := Data.From(8);
      end;
    19:
      { the measures are the same for the whole range }
      Metrics := Where.Metrics;
  else
    Exit;
  end;
  if Metrics.IsEmpty or not Data.Has(0, 4) then
    Exit;
  { the length of the picture, and then the picture }
  Bitmap.Png := Data.Slice(4, Data.U32(0));
  Bitmap.InnerBearingX := Metrics.I8(2);
  Bitmap.InnerBearingY := Metrics.I8(3);
  Bitmap.Advance := Metrics.U8(4);
  Bitmap.HasAdvance := True;
  Bitmap.Ppem := PpemOf(Best);
  Result := not Bitmap.Png.IsEmpty;
end;

{ ---- sbix -------------------------------------------------------------------------- }

function FindInSbix(Font: TSkrifaFont; Glyph: TGlyphID; HasSize: Boolean; Size: Single;
  out Bitmap: TGlyphBitmap): Boolean;
var
  Sbix, Strike, Best, Data, Outline: TFontData;
  I: LongInt;
begin
  Result := False;
  Bitmap := Default(TGlyphBitmap);
  Sbix := Font.Sbix;
  if Sbix.IsEmpty or not Sbix.Has(0, 8) then
    Exit;
  Best := Default(TFontData);
  { each size has a table of its own }
  for I := 0 to LongInt(Sbix.U32(4)) - 1 do
  begin
    if not Sbix.Has(8 + SizeInt(I) * 4, 4) then
      Break;
    Strike := Sbix.At32(8 + SizeInt(I) * 4);
    if not Strike.Has(0, 4) then
      Continue;
    if Best.IsEmpty or IsBetter(Strike.U16(0), Best.U16(0), Size) then
      Best := Strike;
    { any size will do if none is wanted }
    if not HasSize then
      Break;
  end;
  { where the picture of the glyph begins, and where the next does }
  if Best.IsEmpty or not Best.Has(4 + SizeInt(Glyph) * 4, 8) then
    Exit;
  Data := Best.Slice(Best.U32(4 + SizeInt(Glyph) * 4),
    SizeInt(Best.U32(8 + SizeInt(Glyph) * 4)) - Best.U32(4 + SizeInt(Glyph) * 4));
  if not Data.Has(0, 9) then
    Exit;
  { two offsets and the kind of picture stand before it }
  Bitmap.Png := Data.From(8);
  Bitmap.InnerBearingX := Data.I16(0);
  Bitmap.InnerBearingY := Data.I16(2);
  { the picture stands where the outline would be, if there is one }
  Bitmap.BearingX := Font.LeftSideBearing(Glyph);
  Outline := GlyphData(Font, Glyph);
  if Outline.Has(0, 10) then
    Bitmap.BearingY := Outline.I16(4);
  Bitmap.Ppem := Best.U16(0);
  Bitmap.IsFromBottom := True;
  Result := True;
end;

{ ---- both -------------------------------------------------------------------------- }

function HasGlyphBitmap(Font: TSkrifaFont; Glyph: TGlyphID): Boolean;
var
  Ignored: TGlyphBitmap;
begin
  { a font without pictures needs no search }
  Result := not (Font.Cbdt.IsEmpty and Font.Sbix.IsEmpty) and
    (FindInSbix(Font, Glyph, False, 0, Ignored) or FindInCbdt(Font, Glyph, False, 0, Ignored));
end;

function FindGlyphBitmap(Font: TSkrifaFont; Glyph: TGlyphID; Size: Single; out Bitmap: TGlyphBitmap): Boolean;
const
  { the first four bytes of each PNG file }
  kSignature = $89504E47;
begin
  Result := False;
  if Font.Cbdt.IsEmpty and Font.Sbix.IsEmpty then
    Exit;
  { sbix goes first, as in Skia }
  Result := FindInSbix(Font, Glyph, True, Size, Bitmap) or FindInCbdt(Font, Glyph, True, Size, Bitmap);
  if Result and Bitmap.Png.Has(0, 24) and (Bitmap.Png.U32(0) = kSignature) and (Bitmap.Png.U32(16) < 65536) and
    (Bitmap.Png.U32(20) < 65536) then
  begin
    { the size stands in the first piece of a PNG file }
    Bitmap.Width := Bitmap.Png.U32(16);
    Bitmap.Height := Bitmap.Png.U32(20);
  end;
end;

end.
