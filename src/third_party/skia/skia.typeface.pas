{ skia.typeface - a font file, as whoever draws text sees it. After
  include/core/SkFontStyle.h, include/core/SkTypeface.h and
  src/ports/SkTypeface_fontations.cpp of the Skia that is in Chromium 150, and
  src/ports/fontations/src/names.rs and base.rs there. Copyright 2006 The
  Android Open Source Project, Copyright 2013, 2023 Google Inc. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - It is always a file with outlines, which skrifa.font reads.
  - There are no variations yet, nor coloured glyphs.
  - Of the names in other languages only the names of the family are read. }
unit skia.typeface;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses SysUtils, base.memory.scoped_refptr, skrifa.font_data, skrifa.font, skrifa.outline;

type
  TSkGlyphID = Word;

  TSkFontSlant = (kUprightSlant, kItalicSlant, kObliqueSlant);

  { Weight from 1 to 1000, Width from 1 to 9 with 5 as the usual one }
  TSkFontStyle = record
    Weight, Width: LongInt;
    Slant: TSkFontSlant;
    class function Create(AWeight, AWidth: LongInt; ASlant: TSkFontSlant): TSkFontStyle; static;
    class operator Equal(const A, B: TSkFontStyle): Boolean;
  end;

const
  kSkNormalWeight = 400;
  kSkBoldWeight = 700;
  kSkNormalWidth = 5;

type
  TSkTypeface = class(TRefCounted)
  private
    FFont: TSkrifaFont;
    FUniqueID: LongWord;
    FFontStyle: TSkFontStyle;
    FFamilyName: UnicodeString;
    FFamilyNames, FUniqueNames: TArray<UnicodeString>;
    procedure ReadStyle;
    procedure ReadNames;
  public
    { Index: which one of a collection. IsValid is False if it is no font }
    constructor Create(const Bytes: TBytes; Index: LongInt = 0);
    destructor Destroy; override;
    function IsValid: Boolean;
    { 0 if there is none }
    function UnicharToGlyph(C: LongWord): TSkGlyphID;
    function GlyphCount: LongInt;
    function UnitsPerEm: LongInt;
    { empty if there is none }
    function Table(const Name: AnsiString): TFontData;
    function IsBold: Boolean;
    function IsItalic: Boolean;
    function IsFixedPitch: Boolean;
    property Font: TSkrifaFont read FFont;
    { no other typeface has the same }
    property UniqueID: LongWord read FUniqueID;
    property FontStyle: TSkFontStyle read FFontStyle;
    { in English if there is one }
    property FamilyName: UnicodeString read FFamilyName;
    { all by which a page may call it }
    property FamilyNames: TArray<UnicodeString> read FFamilyNames;
    { of this one alone, and not of the family: the full name and that for PostScript }
    property UniqueNames: TArray<UnicodeString> read FUniqueNames;
  end;

implementation

{ TSkFontStyle }

class function TSkFontStyle.Create(AWeight, AWidth: LongInt; ASlant: TSkFontSlant): TSkFontStyle;
begin
  Result.Weight := AWeight;
  if AWeight < 0 then Result.Weight := 0;
  if AWeight > 1000 then Result.Weight := 1000;
  Result.Width := AWidth;
  if AWidth < 1 then Result.Width := 1;
  if AWidth > 9 then Result.Width := 9;
  Result.Slant := ASlant;
end;

class operator TSkFontStyle.Equal(const A, B: TSkFontStyle): Boolean;
begin
  Result := (A.Weight = B.Weight) and (A.Width = B.Width) and (A.Slant = B.Slant);
end;

{ TSkTypeface }

var LastUniqueID: LongWord = 0;

constructor TSkTypeface.Create(const Bytes: TBytes; Index: LongInt);
begin
  FFont := TSkrifaFont.Create(Bytes, Index);
  Inc(LastUniqueID);
  FUniqueID := LastUniqueID;
  FFontStyle := TSkFontStyle.Create(kSkNormalWeight, kSkNormalWidth, kUprightSlant);
  if not IsValid then Exit;
  ReadStyle;
  ReadNames;
end;

destructor TSkTypeface.Destroy;
begin
  FFont.Free;
  inherited;
end;

function TSkTypeface.IsValid: Boolean;
begin
  Result := FFont.IsValid;
end;

procedure TSkTypeface.ReadStyle;
const kItalic = 1; kOblique = $200;
var Table: TFontData; Selection, Width: Word;
begin
  Table := FFont.OS2;
  if not Table.IsEmpty then
  begin
    Selection := Table.U16(62);
    FFontStyle.Weight := Table.U16(4);
    Width := Table.U16(6);
    if (Width >= 1) and (Width <= 9) then FFontStyle.Width := Width;
    if Selection and kItalic <> 0 then FFontStyle.Slant := kItalicSlant
    else if Selection and kOblique <> 0 then FFontStyle.Slant := kObliqueSlant;
  end
  else if not FFont.Head.IsEmpty then
  begin
    Selection := FFont.Head.U16(44);
    if Selection and 1 <> 0 then FFontStyle.Weight := kSkBoldWeight;
    if Selection and 2 <> 0 then FFontStyle.Slant := kItalicSlant;
  end;
end;

procedure TSkTypeface.ReadNames;
const
  kFamilyName = 1;
  kFullName = 4;
  kPostScriptName = 6;
  kTypographicFamilyName = 16;
  kWwsFamilyName = 21;
  kOnlyWws = $100;
var
  Table, Strings: TFontData; I, Rank, BestRank: LongInt; Best: UnicodeString;

  function Text(Entry: SizeInt): UnicodeString;
  var Data: TFontData; J: SizeInt;
  begin
    Data := Strings.Slice(Table.U16(Entry + 10), Table.U16(Entry + 8));
    if Table.U16(Entry) = 1 then
    begin
      { Macintosh: only those letters that are in ASCII too }
      SetLength(Result, Data.Size);
      for J := 0 to Data.Size - 1 do Result[J + 1] := WideChar(Data.U8(J));
    end
    else begin
      SetLength(Result, Data.Size div 2);
      for J := 0 to Data.Size div 2 - 1 do Result[J + 1] := WideChar(Data.U16(J * 2));
    end;
  end;

  { how much it is English }
  function RankOf(Entry: SizeInt; IsFirst: Boolean): LongInt;
  var Platform_, Language: Word;
  begin
    Platform_ := Table.U16(Entry);
    Language := Table.U16(Entry + 4);
    if (Platform_ = 3) and (Language = $409) then Result := 3
    else if (Platform_ = 1) and (Language = 0) then Result := 2
    else if Platform_ = 0 then Result := 1
    else if IsFirst then Result := 0
    else Result := -1;
  end;

  procedure AddName(var Names: TArray<UnicodeString>; const Name: UnicodeString);
  var Known: UnicodeString;
  begin
    if Name = '' then Exit;
    for Known in Names do
      if Known = Name then Exit;
    Insert(Name, Names, Length(Names));
  end;

  { False: there is no such name }
  function Choose(NameID: Word): Boolean;
  var I: LongInt; IsFirst: Boolean;
  begin
    BestRank := -1;
    IsFirst := True;
    for I := 0 to LongInt(Table.U16(2)) - 1 do
      if Table.U16(6 + I * 12 + 6) = NameID then
      begin
        Rank := RankOf(6 + I * 12, IsFirst);
        IsFirst := False;
        if Rank <= BestRank then Continue;
        BestRank := Rank;
        Best := Text(6 + I * 12);
      end;
    Result := BestRank >= 0;
    if Result then FFamilyName := Best;
  end;

begin
  Table := FFont.Table('name');
  if Table.IsEmpty then Exit;
  Strings := Table.From(Table.U16(4));
  if (FFont.OS2.U16(62) and kOnlyWws <> 0) or not Choose(kWwsFamilyName) then
    if not Choose(kTypographicFamilyName) then Choose(kFamilyName);
  AddName(FFamilyNames, FFamilyName);
  for I := 0 to LongInt(Table.U16(2)) - 1 do
    case Table.U16(6 + I * 12 + 6) of
      kFamilyName, kTypographicFamilyName, kWwsFamilyName: AddName(FFamilyNames, Text(6 + I * 12));
      kFullName, kPostScriptName: AddName(FUniqueNames, Text(6 + I * 12));
    end;
end;

function TSkTypeface.UnicharToGlyph(C: LongWord): TSkGlyphID;
begin
  Result := FFont.GlyphOf(C);
end;

function TSkTypeface.GlyphCount: LongInt;
begin
  Result := FFont.GlyphCount;
end;

function TSkTypeface.UnitsPerEm: LongInt;
begin
  Result := FFont.UnitsPerEm;
end;

function TSkTypeface.Table(const Name: AnsiString): TFontData;
begin
  Result := FFont.Table(Name);
end;

function TSkTypeface.IsBold: Boolean;
begin
  Result := FFontStyle.Weight >= 600;
end;

function TSkTypeface.IsItalic: Boolean;
begin
  Result := FFontStyle.Slant <> kUprightSlant;
end;

function TSkTypeface.IsFixedPitch: Boolean;
begin
  Result := FFont.Table('post').U32(12) <> 0;
end;

end.
