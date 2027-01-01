{ skrifa.font - what there is in a font file: its tables, the glyph of each
  character, how wide the glyphs are, and how high lines are. After skrifa
  0.42.1's src/charmap.rs and src/metrics.rs and read-fonts 0.39.2's src/lib.rs
  and src/tables/cmap.rs and hmtx.rs, which Chromium 150 has. Copyright
  2022-2025 the Fontations project. Pascal version copyright (c) 2026
  Andrew Christison. MIT licence, see licences/fontations.txt.

  What is different here:
  - A font keeps the settings for its weight, width and other axes. With other
    settings it is another font. }
unit skrifa.font;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses SysUtils, skrifa.font_data, skrifa.variations;

type
  TGlyphID = LongWord;

  TVariantMapping = (kNoVariant, kUseDefault, kVariantGlyph);

  { those for lines go up from the baseline }
  TSkrifaMetrics = record
    Ascent, Descent, Leading, CapHeight, XHeight, AverageWidth, MaxWidth: Single;
    XMin, YMin, XMax, YMax: Single;
    HasUnderline, HasStrikeout: Boolean;
    UnderlineOffset, UnderlineThickness, StrikeoutOffset, StrikeoutThickness: Single;
    ItalicAngle: Single;
    IsMonospace: Boolean;
  end;

  TSkrifaFont = class
  private type
    { which characters the table that was chosen has }
    TMappingKind = (kNoMapping, kUnicodeBmp, kUnicodeFull, kSymbol);
  private
    FBytes: TBytes;
    FFile, FDirectory: TFontData;
    FTableCount: LongInt;
    FCharacters, FVariants: TFontData;
    FKind: TMappingKind;
    FHead, FHhea, FHmtx, FOS2, FPost, FCblc, FCbdt, FSbix: TFontData;
    FGlyphCount, FLongMetricCount: LongInt;
    FUnitsPerEm: Word;
    FAxes: TVariationAxes;
    FSettings: TVariationSettings;
    FCoords: TVariationCoords;
    FHvar, FMvar: TFontData;
    FGlyphVariations: TGlyphVariations;
    { The glyphs of characters that were asked for last, so that the table is not searched each time. In the upper half is
      the character plus 1, so that 0 is none. }
    FKnownGlyphs: array[0..255] of QWord;
    function GetHasGlyphMap: Boolean;
    function GetIsSymbol: Boolean;
    procedure ChooseMappings;
    function Lookup4(CodePoint: LongWord): TGlyphID;
    function Lookup12(CodePoint: LongWord): TGlyphID;
    function Lookup(CodePoint: LongWord): TGlyphID;
  public
    { what skrifa.outline has read of the tables CFF and CFF2; nil if that is not needed yet }
    Outlines: TObject;
    { Index: which one of a collection. IsValid is False if it is no font }
    constructor Create(const Bytes: TBytes; Index: LongInt = 0); overload;
    constructor Create(const Bytes: TBytes; Index: LongInt; const Settings: TVariationSettings); overload;
    destructor Destroy; override;
    function IsValid: Boolean;
    { empty if there is none }
    function Table(Tag: LongWord): TFontData; overload;
    function Table(const Name: AnsiString): TFontData; overload;
    { 0 if there is none }
    function GlyphOf(CodePoint: LongWord): TGlyphID;
    { with a variation selector after it }
    function GlyphOfVariant(CodePoint, Selector: LongWord; out Glyph: TGlyphID): TVariantMapping;
    { in units of the font, without its settings }
    function AdvanceOf(Glyph: TGlyphID): LongInt;
    function LeftSideBearing(Glyph: TGlyphID): LongInt;
    { with them }
    function VariedAdvanceOf(Glyph: TGlyphID): LongInt;
    { Size is that of an em, in pixels }
    function AdvanceWidth(Glyph: TGlyphID; Size: Single): Single;
    function Metrics(Size: Single): TSkrifaMetrics;
    { it converts to pixels with 6 bits after the point }
    function FixedScale(Size: Single): TFixed;
    property GlyphCount: LongInt read FGlyphCount;
    property UnitsPerEm: Word read FUnitsPerEm;
    property HasGlyphMap: Boolean read GetHasGlyphMap;
    property IsSymbol: Boolean read GetIsSymbol;
    property Head: TFontData read FHead;
    property OS2: TFontData read FOS2;
    { of glyphs that are pictures }
    property Cblc: TFontData read FCblc;
    { and not only pictures }
    function HasOutlines: Boolean;
    property Cbdt: TFontData read FCbdt;
    property Sbix: TFontData read FSbix;
    { those that can be set; none for most fonts }
    property Axes: TVariationAxes read FAxes;
    { one for each axis }
    property Settings: TVariationSettings read FSettings;
    { empty if all are as they are without settings }
    property Coords: TVariationCoords read FCoords;
    { nil if the settings do not change outlines }
    property GlyphVariations: TGlyphVariations read FGlyphVariations;
    { there is a table of how the settings change widths }
    function HasWidthVariations: Boolean;
    property Bytes: TBytes read FBytes;
  end;

{ how many fonts there are in the file: 1, if it is no collection }
function FontCount(const Bytes: TBytes): LongInt;

implementation

uses skrifa.outline;

const
  kCollectionTag = $74746366;
  { of a table }
  kRecordSize = 16;

{ all bytes of the file }
function WholeOf(const Bytes: TBytes): TFontData;
begin
  if Bytes = nil then Result := TFontData.Create(nil, 0) else Result := TFontData.Create(@Bytes[0], Length(Bytes));
end;

function FontCount(const Bytes: TBytes): LongInt;
var Data: TFontData;
begin
  Data := WholeOf(Bytes);
  { a collection says how many there are }
  if Data.U32(0) = kCollectionTag then Result := Data.I32(8) else Result := 1;
end;

{ TSkrifaFont }

constructor TSkrifaFont.Create(const Bytes: TBytes; Index: LongInt);
begin
  Create(Bytes, Index, nil);
end;

destructor TSkrifaFont.Destroy;
begin
  { it has made them, so it takes them away }
  Outlines.Free;
  FGlyphVariations.Free;
  FAxes.Free;
  inherited;
end;

constructor TSkrifaFont.Create(const Bytes: TBytes; Index: LongInt; const Settings: TVariationSettings);
var
  Start: SizeInt;
  Version: LongWord;
begin
  { so that there is one even if the font is broken }
  FAxes := TVariationAxes.Create(TFontData.Create(nil, 0), TFontData.Create(nil, 0));
  FBytes := Bytes;
  FFile := WholeOf(FBytes);
  Start := 0;
  { of a collection: where the font of this number begins }
  if FFile.U32(0) = kCollectionTag then
  begin
    if (Index < 0) or (LongWord(Index) >= FFile.U32(8)) then Exit;
    Start := FFile.U32(12 + 4 * SizeInt(Index));
  end
  else if Index <> 0 then Exit;
  Version := FFile.U32(Start);
  { 1.0, OTTO, true }
  if (Version <> $00010000) and (Version <> $4F54544F) and (Version <> $74727565) then Exit;
  { the table of tables }
  FTableCount := FFile.U16(Start + 4);
  FDirectory := FFile.Slice(Start + 12, FTableCount * kRecordSize);
  if FDirectory.IsEmpty then FTableCount := 0;
  { the tables that are often needed are looked up once }
  FHead := Table('head');
  FHhea := Table('hhea');
  FHmtx := Table('hmtx');
  FOS2 := Table('OS/2');
  FPost := Table('post');
  FCblc := Table('CBLC');
  FCbdt := Table('CBDT');
  FSbix := Table('sbix');
  FUnitsPerEm := FHead.U16(18);
  FGlyphCount := Table('maxp').U16(4);
  FLongMetricCount := FHhea.U16(34);
  { there cannot be more widths than the table has bytes for }
  if FLongMetricCount * 4 > FHmtx.Size then FLongMetricCount := FHmtx.Size div 4;
  ChooseMappings;
  { a font without axes is ready }
  if Table('fvar').IsEmpty then Exit;
  FAxes.Free;
  { the axes, and where the font is on them }
  FAxes := TVariationAxes.Create(Table('fvar'), Table('avar'));
  FSettings := FAxes.Complete(Settings);
  FCoords := FAxes.Location(Settings);
  { all axes are at their middle: nothing changes }
  if FCoords = nil then Exit;
  FHvar := Table('HVAR');
  FMvar := Table('MVAR');
  if not Table('gvar').IsEmpty then FGlyphVariations := TGlyphVariations.Create(Table('gvar'));
end;

function TSkrifaFont.IsValid: Boolean;
begin
  Result := FTableCount > 0;
end;

{ the entry with this name says where the table is }
function TSkrifaFont.Table(Tag: LongWord): TFontData;
var I: LongInt;
begin
  for I := 0 to FTableCount - 1 do
    if FDirectory.U32(I * kRecordSize) = Tag then
      Exit(FFile.Slice(FDirectory.U32(I * kRecordSize + 8), FDirectory.U32(I * kRecordSize + 12)));
  Result := TFontData.Create(nil, 0);
end;

function TSkrifaFont.Table(const Name: AnsiString): TFontData;
begin
  Result := Table(FontTag(Name));
end;

{ --- the glyphs of characters }

{ those for symbols go before all others, and those with all of Unicode before those with its first 65,536 }
procedure TSkrifaFont.ChooseMappings;
const
  kUnicode = 0;
  kIso = 2;
  kWindows = 3;
var
  Data, Subtable: TFontData;
  I, Platform_, Encoding, Format: LongInt;
  Kind: TMappingKind;
begin
  Data := Table('cmap');
  { the last ones go first, so that of two of the same kind the later is used }
  for I := Data.U16(2) - 1 downto 0 do
  begin
    Platform_ := Data.U16(4 + I * 8);
    Encoding := Data.U16(6 + I * 8);
    Subtable := Data.At32(8 + I * 8);
    Format := Subtable.U16(0);
    { the table for characters with a variation selector }
    if (Platform_ = kUnicode) and (Encoding = 5) then
    begin
      if (Format = 14) and FVariants.IsEmpty then FVariants := Subtable;
      Continue;
    end;
    { for symbols, for all of Unicode, or for its first part }
    if (Platform_ = kWindows) and (Encoding = 0) then Kind := kSymbol
    else if (Platform_ = kWindows) and (Encoding = 10) or (Platform_ = kUnicode) and (Encoding = 4) then
      Kind := kUnicodeFull
    else if (Platform_ = kIso) or (Platform_ = kUnicode) or (Platform_ = kWindows) and (Encoding = 1) then
      Kind := kUnicodeBmp
    else Continue;
    { only two formats are read, and only a better table takes the place of
      another }
    if (Format <> 4) and (Format <> 12) or (Kind <= FKind) then Continue;
    FKind := Kind;
    FCharacters := Subtable;
  end;
end;

function TSkrifaFont.HasOutlines: Boolean;
begin
  Result := not Table('glyf').IsEmpty or not Table('CFF ').IsEmpty or not Table('CFF2').IsEmpty;
end;

function TSkrifaFont.GetHasGlyphMap: Boolean;
begin
  Result := FKind <> kNoMapping;
end;

function TSkrifaFont.GetIsSymbol: Boolean;
begin
  Result := FKind = kSymbol;
end;

{ the format with segments, for the first 65,536 characters }
function TSkrifaFont.Lookup4(CodePoint: LongWord): TGlyphID;
var
  Doubled, Low, High, Middle, Delta, RangeOffset, Ends, Starts, Deltas, Ranges: SizeInt;
begin
  Result := 0;
  if CodePoint > $FFFF then Exit;
  { four lists follow each other: ends, starts, distances and offsets of the
    segments }
  Doubled := FCharacters.U16(6) and not 1;
  Ends := 14;
  Starts := Ends + Doubled + 2;
  Deltas := Starts + Doubled;
  Ranges := Deltas + Doubled;
  Low := 0;
  High := Doubled div 2;
  { the segment with the character, by halving }
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    if CodePoint < FCharacters.U16(Starts + Middle * 2) then High := Middle
    else if CodePoint > FCharacters.U16(Ends + Middle * 2) then Low := Middle + 1
    else
    begin
      Delta := FCharacters.U16(Deltas + Middle * 2);
      RangeOffset := FCharacters.U16(Ranges + Middle * 2);
      { the glyph is the character and a distance }
      if RangeOffset = 0 then Exit((CodePoint + Delta) and $FFFF);
      { or it stands in a list, and the offset counts from its own place }
      Result := FCharacters.U16(Ranges + Middle * 2 + (RangeOffset and not 1) +
        (CodePoint - FCharacters.U16(Starts + Middle * 2)) * 2);
      if Result <> 0 then Result := (Result + Delta) and $FFFF;
      Exit;
    end;
  end;
end;

{ the format with groups of characters in a row, for all of Unicode }
function TSkrifaFont.Lookup12(CodePoint: LongWord): TGlyphID;
var Low, High, Middle, Group: SizeInt;
begin
  Low := 0;
  High := FCharacters.U32(12);
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    Group := 16 + Middle * 12;
    if CodePoint < FCharacters.U32(Group) then High := Middle
    else if CodePoint > FCharacters.U32(Group + 4) then Low := Middle + 1
    { the glyphs of a group are in a row too }
    else Exit(FCharacters.U32(Group + 8) + (CodePoint - FCharacters.U32(Group)));
  end;
  Result := 0;
end;

function TSkrifaFont.Lookup(CodePoint: LongWord): TGlyphID;
var
  Known: QWord;
begin
  Known := FKnownGlyphs[CodePoint and 255];
  if Known shr 32 = QWord(CodePoint) + 1 then Exit(LongWord(Known));
  if FCharacters.U16(0) = 4 then Result := Lookup4(CodePoint) else Result := Lookup12(CodePoint);
  FKnownGlyphs[CodePoint and 255] := (QWord(CodePoint) + 1) shl 32 or Result;
end;

function TSkrifaFont.GlyphOf(CodePoint: LongWord): TGlyphID;
begin
  if FKind = kNoMapping then Exit(0);
  Result := Lookup(CodePoint);
  { symbols often stand at F000 and on }
  if (Result = 0) and (FKind = kSymbol) and (CodePoint <= $FF) then Result := Lookup(CodePoint + $F000);
end;

function TSkrifaFont.GlyphOfVariant(CodePoint, Selector: LongWord; out Glyph: TGlyphID): TVariantMapping;
var
  Low, High, Middle, Item: SizeInt;
  Start: LongWord;
  Entries: TFontData;
begin
  Glyph := 0;
  { the selector, by halving }
  Low := 0;
  High := FVariants.U32(6);
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    Item := 10 + Middle * 11;
    if Selector < FVariants.U24(Item) then High := Middle
    else if Selector > FVariants.U24(Item) then Low := Middle + 1
    else Break;
  end;
  { the font does not know it }
  if Low >= High then Exit(kNoVariant);
  { those that look as without a selector }
  Entries := FVariants.At32(Item + 3);
  Low := 0;
  High := Entries.U32(0);
  { ranges of characters, by halving }
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    Start := Entries.U24(4 + Middle * 4);
    if CodePoint < Start then High := Middle
    else if CodePoint > Start + Entries.U8(7 + Middle * 4) then Low := Middle + 1
    else Exit(kUseDefault);
  end;
  { those that have a glyph of their own }
  Entries := FVariants.At32(Item + 7);
  Low := 0;
  High := Entries.U32(0);
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    Start := Entries.U24(4 + Middle * 5);
    if CodePoint < Start then High := Middle
    else if CodePoint > Start then Low := Middle + 1
    else
    begin
      Glyph := Entries.U16(7 + Middle * 5);
      Exit(kVariantGlyph);
    end;
  end;
  Result := kNoVariant;
end;

{ --- sizes }

function TSkrifaFont.AdvanceOf(Glyph: TGlyphID): LongInt;
var Index: SizeInt;
begin
  Index := Glyph;
  { the last width is that of all glyphs after it }
  if Index >= FLongMetricCount then Index := FLongMetricCount - 1;
  Result := FHmtx.U16(Index * 4);
end;

function TSkrifaFont.LeftSideBearing(Glyph: TGlyphID): LongInt;
begin
  { behind the pairs of width and bearing there are only bearings }
  if Glyph < LongWord(FLongMetricCount) then Result := FHmtx.I16(SizeInt(Glyph) * 4 + 2)
  else Result := FHmtx.I16(SizeInt(FLongMetricCount) * 2 + SizeInt(Glyph) * 2);
end;

function TSkrifaFont.HasWidthVariations: Boolean;
begin
  Result := not FHvar.IsEmpty;
end;

function TSkrifaFont.VariedAdvanceOf(Glyph: TGlyphID): LongInt;
var Bearing, Move: LongInt;
begin
  Result := AdvanceOf(Glyph);
  if FCoords = nil then Exit;
  { the table of widths says it, or if there is none, the outline }
  if HasWidthVariations then Move := HvarDelta(FHvar, 8, Glyph, FCoords)
  else GlyphSizeDeltas(Self, Glyph, Bearing, Move);
  Inc(Result, Move);
end;

function TSkrifaFont.FixedScale(Size: Single): TFixed;
begin
  Result := DivFixed(Trunc(Size * 64), FUnitsPerEm);
end;

function TSkrifaFont.AdvanceWidth(Glyph: TGlyphID; Size: Single): Single;
begin
  { a glyph that is not there has no width }
  if (Glyph >= LongWord(FGlyphCount)) or (FUnitsPerEm = 0) then Exit(0);
  Result := FixedToSingle(MulDiv(FixedScale(Size), VariedAdvanceOf(Glyph), 64));
end;

function TSkrifaFont.Metrics(Size: Single): TSkrifaMetrics;
const kUseTypoMetrics = 1 shl 7;
var
  Scale: Single;

  { the measures the designer wanted }
  procedure UseTypo;
  begin
    Result.Ascent := FOS2.I16(68) * Scale;
    Result.Descent := FOS2.I16(70) * Scale;
    Result.Leading := FOS2.I16(72) * Scale;
  end;

  { the height of a line }
  procedure ReadLineMetrics;
  begin
    { the font asks for them }
    if not FOS2.IsEmpty and (FOS2.U16(62) and kUseTypoMetrics <> 0) then
    begin
      UseTypo;
      Exit;
    end;
    Result.Ascent := FHhea.I16(4) * Scale;
    Result.Descent := FHhea.I16(6) * Scale;
    Result.Leading := FHhea.I16(8) * Scale;
    { and if they are 0, the other two pairs are tried in turn }
    if (Result.Ascent <> 0) or (Result.Descent <> 0) or FOS2.IsEmpty then Exit;
    if (FOS2.I16(68) <> 0) or (FOS2.I16(70) <> 0) then UseTypo
    else
    begin
      { the last resort: the measures for Windows, of which the lower one counts
        downwards }
      Result.Ascent := FOS2.U16(74) * Scale;
      Result.Descent := -(FOS2.U16(76) * Scale);
    end;
  end;

  { adds what the settings of the axes change }
  procedure Vary(var Value: Single; const Name: AnsiString);
  begin
    Value := Value + Single(MvarDelta(FMvar, FontTag(Name), FCoords) * Scale);
  end;

begin
  Result := Default(TSkrifaMetrics);
  if FUnitsPerEm = 0 then Scale := 1 else Scale := Size / FUnitsPerEm;
  { the box around all glyphs }
  Result.XMin := FHead.I16(36) * Scale;
  Result.YMin := FHead.I16(38) * Scale;
  Result.XMax := FHead.I16(40) * Scale;
  Result.YMax := FHead.I16(42) * Scale;
  if not FPost.IsEmpty then
  begin
    { a font for programs, in which all glyphs are equally wide }
    Result.IsMonospace := FPost.U32(12) <> 0;
    Result.ItalicAngle := FPost.I32(4) / 65536;
    Result.HasUnderline := True;
    Result.UnderlineOffset := FPost.I16(8) * Scale;
    Result.UnderlineThickness := FPost.I16(10) * Scale;
  end;
  Result.MaxWidth := FHhea.U16(10) * Scale;
  if not FOS2.IsEmpty then
  begin
    Result.AverageWidth := FOS2.I16(2) * Scale;
    { only newer versions of the table have the heights of letters }
    if FOS2.U16(0) >= 2 then
    begin
      Result.XHeight := FOS2.I16(86) * Scale;
      Result.CapHeight := FOS2.I16(88) * Scale;
    end;
    Result.HasStrikeout := True;
    Result.StrikeoutThickness := FOS2.I16(26) * Scale;
    Result.StrikeoutOffset := FOS2.I16(28) * Scale;
  end;
  ReadLineMetrics;
  { a font whose measures stay as they are }
  if FMvar.IsEmpty then Exit;
  Vary(Result.Ascent, 'hasc');
  Vary(Result.Descent, 'hdsc');
  Vary(Result.Leading, 'hlgp');
  if FOS2.U16(0) >= 2 then
  begin
    Vary(Result.CapHeight, 'cpht');
    Vary(Result.XHeight, 'xhgt');
  end;
  if Result.HasUnderline then
  begin
    Vary(Result.UnderlineOffset, 'undo');
    Vary(Result.UnderlineThickness, 'unds');
  end;
  if Result.HasStrikeout then
  begin
    Vary(Result.StrikeoutOffset, 'stro');
    Vary(Result.StrikeoutThickness, 'strs');
  end;
end;

end.
