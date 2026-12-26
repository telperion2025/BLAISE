{ skrifa.bitmap - glyphs that are pictures, such as emoji: the tables CBLC and CBDT, or sbix. After read-fonts 0.39.2's
  src/tables/bitmap.rs, cbdt.rs and sbix.rs, which Chromium 150 has, and its Skia's
  src/ports/fontations/src/bitmap.rs.
  Copyright 2022-2025 the Fontations project, Copyright 2023 Google LLC. Pascal version copyright (c) 2026 telperion2025.
  MIT licence, see licences/fontations.txt; BSD licence for the last, see licences/skia.txt.

  What is different here:
  - Only pictures in the PNG format, and not those that are masks for one colour. }
unit skrifa.bitmap;

{$mode delphi}{$H+}{$excessprecision off}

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
  if not Table.Has(0, 8) then
    Exit;
  Where.Format := Table.U16(2);
  Where.Offset := Table.U32(4);
  Index := Glyph - First;
  case Table.U16(0) of
    1:
      if Table.Has(8 + Index * 4, 8) then
        Result := Span(Table.U32(8 + Index * 4), Table.U32(12 + Index * 4));
    2:
      if Table.Has(8, 12) then
      begin
        Where.Metrics := Table.Slice(12, 8);
        Where.Size := Table.U32(8);
        Where.Offset := Where.Offset + SizeInt(Index) * Where.Size;
        Result := True;
      end;
    3:
      if Table.Has(8 + Index * 2, 4) then
        Result := Span(Table.U16(8 + Index * 2), Table.U16(10 + Index * 2));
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
  Size := Cblc.Slice(8 + SizeInt(Strike) * kBitmapSizeLength, kBitmapSizeLength);
  if Size.IsEmpty or (Glyph < Size.U16(40)) or (Glyph > Size.U16(42)) then
    Exit;
  List := Cblc.Slice(Size.U32(0), Size.U32(4));
  for I := 0 to LongInt(Size.U32(8)) - 1 do
  begin
    Item := List.Slice(SizeInt(I) * 8, 8);
    if Item.IsEmpty then
      Exit;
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

  function PpemOf(Strike: LongInt): LongInt;
  begin
    Result := Cblc.U8(8 + SizeInt(Strike) * kBitmapSizeLength + 45);
  end;

begin
  Result := False;
  Bitmap := Default(TGlyphBitmap);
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
  if not Locate(Cblc, Best, Glyph, Where) then
    Exit;
  Data := Font.Cbdt.Slice(Where.Offset, Where.Size);
  { small ones: height, width, bearings and advance; big ones have the same first }
  case Where.Format of
    17:
      begin
        Metrics := Data.Slice(0, 5);
        Data := Data.From(5);
      end;
    18:
      begin
        Metrics := Data.Slice(0, 8);
        Data := Data.From(8);
      end;
    19:
      Metrics := Where.Metrics;
  else
    Exit;
  end;
  if Metrics.IsEmpty or not Data.Has(0, 4) then
    Exit;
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
  for I := 0 to LongInt(Sbix.U32(4)) - 1 do
  begin
    if not Sbix.Has(8 + SizeInt(I) * 4, 4) then
      Break;
    Strike := Sbix.At32(8 + SizeInt(I) * 4);
    if not Strike.Has(0, 4) then
      Continue;
    if Best.IsEmpty or IsBetter(Strike.U16(0), Best.U16(0), Size) then
      Best := Strike;
    if not HasSize then
      Break;
  end;
  if Best.IsEmpty or not Best.Has(4 + SizeInt(Glyph) * 4, 8) then
    Exit;
  Data := Best.Slice(Best.U32(4 + SizeInt(Glyph) * 4),
    SizeInt(Best.U32(8 + SizeInt(Glyph) * 4)) - Best.U32(4 + SizeInt(Glyph) * 4));
  if not Data.Has(0, 9) then
    Exit;
  Bitmap.Png := Data.From(8);
  Bitmap.InnerBearingX := Data.I16(0);
  Bitmap.InnerBearingY := Data.I16(2);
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
  Result := not (Font.Cbdt.IsEmpty and Font.Sbix.IsEmpty) and
    (FindInSbix(Font, Glyph, False, 0, Ignored) or FindInCbdt(Font, Glyph, False, 0, Ignored));
end;

function FindGlyphBitmap(Font: TSkrifaFont; Glyph: TGlyphID; Size: Single; out Bitmap: TGlyphBitmap): Boolean;
const
  kSignature = $89504E47;
begin
  Result := False;
  if Font.Cbdt.IsEmpty and Font.Sbix.IsEmpty then
    Exit;
  Result := FindInSbix(Font, Glyph, True, Size, Bitmap) or FindInCbdt(Font, Glyph, True, Size, Bitmap);
  if Result and Bitmap.Png.Has(0, 24) and (Bitmap.Png.U32(0) = kSignature) and (Bitmap.Png.U32(16) < 65536) and
    (Bitmap.Png.U32(20) < 65536) then
  begin
    Bitmap.Width := Bitmap.Png.U32(16);
    Bitmap.Height := Bitmap.Png.U32(20);
  end;
end;

end.
