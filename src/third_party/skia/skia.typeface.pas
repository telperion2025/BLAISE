{ skia.typeface - a font file, as whoever draws text sees it. After
  include/core/SkFontStyle.h, include/core/SkTypeface.h and
  src/ports/SkTypeface_fontations.cpp of the Skia that is in Chromium 150, and
  src/ports/fontations/src/names.rs and base.rs there. Copyright 2006 The
  Android Open Source Project, Copyright 2013, 2023 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - It is always a file with outlines, which skrifa.font reads.
  - There are no coloured glyphs yet.
  - Of the names in other languages only the names of the family are read. }
unit skia.typeface;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses SysUtils, base.memory.scoped_refptr, skrifa.font_data, skrifa.font, skrifa.outline,
  skrifa.variations;

type
  TSkGlyphID = Word;

  TSkFontSlant = (kUprightSlant, kItalicSlant, kObliqueSlant);

  { Weight from 1 to 1000, Width from 1 to 9 with 5 as the usual one }
  TSkFontStyle = record
    Weight, Width: LongInt;
    Slant: TSkFontSlant;
    { anything out of range is set to the nearest value }
    class function Create(AWeight, AWidth: LongInt; ASlant: TSkFontSlant): TSkFontStyle; static;
    class operator Equal(const A, B: TSkFontStyle): Boolean;
  end;

const
  { the numbers that pages use for normal and bold }
  kSkNormalWeight = 400;
  kSkBoldWeight = 700;
  kSkNormalWidth = 5;

type
  { one font of a file, with its settings }
  TSkTypeface = class(TRefCounted)
  private
    { reads the tables of the file }
    FFont: TSkrifaFont;
    { which one of the file }
    FIndex: LongInt;
    { no other font has this number }
    FUniqueID: LongWord;
    FFontStyle: TSkFontStyle;
    FFamilyName: UnicodeString;
    { its names in all languages, and those that only this one has }
    FFamilyNames, FUniqueNames: TArray<UnicodeString>;
    procedure ReadStyle;
    { the settings can change the style }
    procedure VaryStyle;
    procedure ReadNames;
  public
    { Index: which one of a collection. IsValid is False if it is no font }
    constructor Create(const Bytes: TBytes; Index: LongInt = 0); overload;
    constructor Create(const Bytes: TBytes; Index: LongInt; const Settings: TVariationSettings); overload;
    destructor Destroy; override;
    function IsValid: Boolean;
    { the same with other settings, of which those count that the font knows. It may be this one }
    function Clone(const Settings: TVariationSettings): scoped_refptr<TSkTypeface>;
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

{ a style with proper numbers }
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

{ all three have to be the same }
class operator TSkFontStyle.Equal(const A, B: TSkFontStyle): Boolean;
begin
  Result := (A.Weight = B.Weight) and (A.Width = B.Width) and (A.Slant = B.Slant);
end;

{ TSkTypeface }

var LastUniqueID: LongWord = 0;

constructor TSkTypeface.Create(const Bytes: TBytes; Index: LongInt);
begin
  Create(Bytes, Index, nil);
end;

constructor TSkTypeface.Create(const Bytes: TBytes; Index: LongInt; const Settings: TVariationSettings);
begin
  FIndex := Index;
  FFont := TSkrifaFont.Create(Bytes, Index, Settings);
  { so that letters that are kept are never those of another font }
  Inc(LastUniqueID);
  FUniqueID := LastUniqueID;
  FFontStyle := TSkFontStyle.Create(kSkNormalWeight, kSkNormalWidth, kUprightSlant);
  { without a font there is nothing to read }
  if not IsValid then Exit;
  { what the file says of itself, and then what the settings change }
  ReadStyle;
  VaryStyle;
  ReadNames;
end;

function TSkTypeface.Clone(const Settings: TVariationSettings): scoped_refptr<TSkTypeface>;
var Wanted: TVariationSettings; Setting: TVariationSetting; Coords: TVariationCoords; I: LongInt; IsSame: Boolean;
begin
  { what is not among them stays as it is }
  Wanted := Copy(FFont.Settings);
  for Setting in Settings do
    for I := 0 to High(Wanted) do
      if Wanted[I].Tag = Setting.Tag then Wanted[I].Value := Setting.Value;
  { the same place on all axes means that it looks the same }
  Coords := FFont.Axes.Location(Wanted);
  IsSame := Length(Coords) = Length(FFont.Coords);
  if IsSame then
    { one other number is enough }
    for I := 0 to High(Coords) do IsSame := IsSame and (Coords[I] = FFont.Coords[I]);
  { another font from the same bytes }
  if IsSame then Result.Assign(Self) else Result.Assign(TSkTypeface.Create(FFont.Bytes, FIndex, Wanted));
end;

destructor TSkTypeface.Destroy;
begin
  FFont.Free;
  inherited;
end;

{ False if the file is broken }
function TSkTypeface.IsValid: Boolean;
begin
  Result := FFont.IsValid;
end;

procedure TSkTypeface.ReadStyle;
{ bits of the table }
const kItalic = 1; kOblique = $200;
var Table: TFontData; Selection, Width: Word;
begin
  Table := FFont.OS2;
  { newer fonts say it in this table }
  if not Table.IsEmpty then
  begin
    Selection := Table.U16(62);
    FFontStyle.Weight := Table.U16(4);
    Width := Table.U16(6);
    { a width beyond these numbers is no width }
    if (Width >= 1) and (Width <= 9) then FFontStyle.Width := Width;
    if Selection and kItalic <> 0 then FFontStyle.Slant := kItalicSlant
    else if Selection and kOblique <> 0 then FFontStyle.Slant := kObliqueSlant;
  end
  { older ones have only two bits for it }
  else if not FFont.Head.IsEmpty then
  begin
    Selection := FFont.Head.U16(44);
    if Selection and 1 <> 0 then FFontStyle.Weight := kSkBoldWeight;
    if Selection and 2 <> 0 then FFontStyle.Slant := kItalicSlant;
  end;
end;

{ to the nearest, and halves away from 0 }
function RoundOf(Value: Single): LongInt;
begin
  if Value < 0 then Result := -Trunc(Double(-Value) + 0.5) else Result := Trunc(Double(Value) + 0.5);
end;

procedure TSkTypeface.VaryStyle;
const
  { up to which value each width goes }
  kWidths: array[1..8] of Single = (56.25, 68.75, 81.25, 93.75, 106.25, 118.75, 137.5, 175);
var Setting: TVariationSetting; HasSlant, HasItalic, IsSlanted, IsItalic: Boolean; Width: LongInt;
begin
  { which settings the font has, and which are used }
  HasSlant := False;
  HasItalic := False;
  IsSlanted := False;
  IsItalic := False;
  for Setting in FFont.Settings do
    { how bold it is }
    if Setting.Tag = FontTag('wght') then FFontStyle.Weight := RoundOf(Setting.Value)
    else if Setting.Tag = FontTag('wdth') then
    begin
      Width := 1;
      { the first one that is wide enough }
      while (Width < 9) and (Setting.Value > kWidths[Width]) do Inc(Width);
      { from percent to 1 to 9 }
      FFontStyle.Width := Width;
    end
    else if Setting.Tag = FontTag('slnt') then
    begin
      HasSlant := True;
      { any angle is slanted }
      IsSlanted := Setting.Value <> 0;
    end
    else if Setting.Tag = FontTag('ital') then
    begin
      HasItalic := True;
      IsItalic := Setting.Value <> 0;
    end;
  { italic counts more than slanted }
  if IsItalic then FFontStyle.Slant := kItalicSlant
  else if IsSlanted then FFontStyle.Slant := kObliqueSlant
  { the font was slanted, but the settings have put it upright }
  else if HasItalic and (HasSlant or (FFontStyle.Slant = kItalicSlant)) then FFontStyle.Slant := kUprightSlant
  else if HasSlant and (FFontStyle.Slant = kObliqueSlant) then FFontStyle.Slant := kUprightSlant;
end;

{ the names that the file gives }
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

  { one of them as text }
  function Text(Entry: SizeInt): UnicodeString;
  var Data: TFontData; J: SizeInt;
  begin
    { the name lies apart, and the entry says where }
    Data := Strings.Slice(Table.U16(Entry + 10), Table.U16(Entry + 8));
    if Table.U16(Entry) = 1 then
    begin
      { Macintosh: only those letters that are in ASCII too }
      SetLength(Result, Data.Size);
      for J := 0 to Data.Size - 1 do Result[J + 1] := WideChar(Data.U8(J));
    end
    else begin
      SetLength(Result, Data.Size div 2);
      { two bytes for each letter }
      for J := 0 to Data.Size div 2 - 1 do Result[J + 1] := WideChar(Data.U16(J * 2));
    end;
  end;

  { how much it is English }
  function RankOf(Entry: SizeInt; IsFirst: Boolean): LongInt;
  var Platform_, Language: Word;
  begin
    Platform_ := Table.U16(Entry);
    Language := Table.U16(Entry + 4);
    { Windows, in American English }
    if (Platform_ = 3) and (Language = $409) then Result := 3
    { Macintosh, in English }
    else if (Platform_ = 1) and (Language = 0) then Result := 2
    { Unicode, with no language given }
    else if Platform_ = 0 then Result := 1
    else if IsFirst then Result := 0
    else Result := -1;
  end;

  procedure AddName(var Names: TArray<UnicodeString>; const Name: UnicodeString);
  var Known: UnicodeString;
  begin
    { empty names, and those that are there already, are left out }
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
        { the first one of the best kind is taken }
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
  { the letters of all names come after the entries }
  Strings := Table.From(Table.U16(4));
  { the names that fit best come first, and the oldest kind last }
  if (FFont.OS2.U16(62) and kOnlyWws <> 0) or not Choose(kWwsFamilyName) then
    if not Choose(kTypographicFamilyName) then Choose(kFamilyName);
  AddName(FFamilyNames, FFamilyName);
  { every name, for looking it up later }
  for I := 0 to LongInt(Table.U16(2)) - 1 do
    case Table.U16(6 + I * 12 + 6) of
      kFamilyName, kTypographicFamilyName, kWwsFamilyName: AddName(FFamilyNames, Text(6 + I * 12));
      { these name one font exactly }
      kFullName, kPostScriptName: AddName(FUniqueNames, Text(6 + I * 12));
    end;
end;

{ 0 if it has no such letter }
function TSkTypeface.UnicharToGlyph(C: LongWord): TSkGlyphID;
begin
  Result := FFont.GlyphOf(C);
end;

function TSkTypeface.GlyphCount: LongInt;
begin
  Result := FFont.GlyphCount;
end;

{ the square in which letters are drawn has so many units }
function TSkTypeface.UnitsPerEm: LongInt;
begin
  Result := FFont.UnitsPerEm;
end;

{ the bytes of a table, for others }
function TSkTypeface.Table(const Name: AnsiString): TFontData;
begin
  Result := FFont.Table(Name);
end;

function TSkTypeface.IsBold: Boolean;
begin
  { from here on a font counts as bold, as in Skia }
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
