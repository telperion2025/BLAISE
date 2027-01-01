{ harfbuzz_shape - shapes the texts that tools/harfbuzz_shape.py gives it, to be
  compared with HarfBuzz's own tests. It reads a line for each text:
    font, number in the font, size (0: the units of the font), direction or -,
    script or -, language or -, cluster level, flags, settings of a variable
    font (wght=600, with commas between, or -), what is before the text,
    the text and what is after it (characters in hexadecimal with commas
    between, or -), and features (tag, value, start and end with commas
    between) for as many as there are, all with a tabulator between.
  For each it writes a line with the glyphs: number, cluster, x and y offset, x
  and y advance, and flags. Copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
program harfbuzz_shape;

{$mode delphi}{$H+}{$pointermath on}

uses SysUtils, Math, Classes, Generics.Collections, skrifa.font_data, skrifa.variations, skrifa.font, harfbuzz.unicode,
  harfbuzz.buffer, harfbuzz.layout, harfbuzz.shaper, harfbuzz.shape;

type
  { What HarfBuzz itself reads in a font file and Chromium doesn't leave to it:
    seldom used kinds of tables of characters, and widths and heights }
  TTestFont = class(THbFont)
  private
    FCharacters, FHmtx, FVmtx, FVorg, FGlyf: TFontData;
    FGlyphCount: LongInt;
    function MetricOf(const Table: TFontData; Header: AnsiString; Glyph, Default_: LongInt; Bearing: Boolean): LongInt;
    function GlyphData(Glyph: LongInt): TFontData;
  public
    constructor Create(Face: THbFace);
    function NominalGlyph(C: LongWord; out Glyph: LongWord): Boolean; override;
    function GlyphHAdvance(Glyph: LongWord): LongInt; override;
    function GlyphVAdvance(Glyph: LongWord): LongInt; override;
    function GlyphVOrigin(Glyph: LongWord; out X, Y: LongInt): Boolean; override;
    function GlyphExtents(Glyph: LongWord; out Extents: THbGlyphExtents): Boolean; override;
  end;

  { keeps the fonts that it has read, as many texts have the same }
  TShaper = class
  private
    FFonts: TDictionary<string, THbFace>;
    FBuffer: THarfBuzzBuffer;
    function FaceOf(const Name: string; Index: LongInt; const Settings: string): THbFace;
  public
    constructor Create;
    destructor Destroy; override;
    function Shape(const Line: string): string;
  end;

{ TTestFont }

constructor TTestFont.Create(Face: THbFace);
const
  { the kinds of tables from the best on }
  kWanted: array[0..7, 0..1] of Byte = ((3, 10), (0, 6), (0, 4), (3, 1), (0, 3), (0, 2), (0, 1), (0, 0));
var Table, Subtable: TFontData; I, J: LongInt;
begin
  inherited;
  FHmtx := Face.Font.Table('hmtx');
  FVmtx := Face.Font.Table('vmtx');
  FVorg := Face.Font.Table('VORG');
  FGlyf := Face.Font.Table('glyf');
  FGlyphCount := Face.Font.GlyphCount;
  { the first kind that the font has is taken }
  Table := Face.Font.Table('cmap');
  for I := 0 to High(kWanted) do
    for J := 0 to LongInt(Table.U16(2)) - 1 do
      if (Table.U16(4 + J * 8) = kWanted[I, 0]) and (Table.U16(6 + J * 8) = kWanted[I, 1]) then
      begin
        Subtable := Table.At32(8 + J * 8);
        { the usual kinds are read by BLAISE itself }
        if Subtable.U16(0) in [0, 6, 10, 13] then FCharacters := Subtable;
        Exit;
      end;
end;

{ the glyph of a character }
function TTestFont.NominalGlyph(C: LongWord; out Glyph: LongWord): Boolean;
var Lo, Hi, M: LongInt; Start: SizeInt;
begin
  if FCharacters.IsEmpty then Exit(inherited);
  Glyph := 0;
  case FCharacters.U16(0) of
    { one byte for each of the first 256 }
    0: if C < 256 then Glyph := FCharacters.U8(6 + C);
    { a list for some characters in a row }
    6: if (C >= FCharacters.U16(6)) and (C - FCharacters.U16(6) < FCharacters.U16(8)) then
      Glyph := FCharacters.U16(10 + (C - FCharacters.U16(6)) * 2);
    { the same for characters with large numbers }
    10: if (C >= FCharacters.U32(12)) and (C - FCharacters.U32(12) < FCharacters.U32(16)) then
      Glyph := FCharacters.U16(20 + (C - FCharacters.U32(12)) * 2);
    { ranges, each with one glyph for all, found by halving }
    13: begin
      Lo := 0;
      Hi := FCharacters.I32(12) - 1;
      while Lo <= Hi do
      begin
        M := (Lo + Hi) shr 1;
        Start := 16 + SizeInt(M) * 12;
        if C < FCharacters.U32(Start) then Hi := M - 1
        else if C > FCharacters.U32(Start + 4) then Lo := M + 1
        else begin
          Glyph := FCharacters.U32(Start + 8);
          Break;
        end;
      end;
    end;
  end;
  Result := Glyph <> 0;
end;

{ from hmtx or vmtx, whose length Header has }
function TTestFont.MetricOf(const Table: TFontData; Header: AnsiString; Glyph, Default_: LongInt;
  Bearing: Boolean): LongInt;
var Long: LongInt;
begin
  { so many have both a width and a bearing; those after them have only a
    bearing }
  Long := Min(Face.Font.Table(Header).U16(34), Table.Size div 4);
  if Long = 0 then Exit(Default_);
  if Glyph >= Max(FGlyphCount, Long) then Exit(0);
  { all after the last one have its width }
  if not Bearing then Result := Table.U16(Min(Glyph, Long - 1) * 4)
  else if Glyph < Long then Result := Table.I16(Glyph * 4 + 2)
  else Result := Table.I16(Long * 4 + (Glyph - Long) * 2);
end;

{ as the settings of a variable font change it }
function TTestFont.GlyphHAdvance(Glyph: LongWord): LongInt;
begin
  Result := EmScaleX(MetricOf(FHmtx, 'hhea', Glyph, Face.UnitsPerEm div 2, False)
    + Face.Font.VariedAdvanceOf(Glyph) - Face.Font.AdvanceOf(Glyph));
end;

function TTestFont.GlyphVAdvance(Glyph: LongWord): LongInt;
begin
  if FVmtx.IsEmpty then Result := inherited
  else Result := EmScaleY(-MetricOf(FVmtx, 'vhea', Glyph, Face.UnitsPerEm, False));
end;

{ the outline of a glyph as the file has it }
function TTestFont.GlyphData(Glyph: LongInt): TFontData;
var Loca: TFontData; Start, End_: SizeInt;
begin
  Loca := Face.Font.Table('loca');
  { offsets are written short, as halves, or long }
  if Face.Font.Head.U16(50) = 0 then
  begin
    Start := SizeInt(Loca.U16(Glyph * 2)) * 2;
    End_ := SizeInt(Loca.U16(Glyph * 2 + 2)) * 2;
  end
  else begin
    Start := Loca.U32(Glyph * 4);
    End_ := Loca.U32(Glyph * 4 + 4);
  end;
  if (Glyph >= FGlyphCount) or (End_ <= Start) then Result := TFontData.Create(nil, 0)
  else Result := FGlyf.Slice(Start, End_ - Start);
end;

{ where the glyph hangs when text runs from top to bottom }
function TTestFont.GlyphVOrigin(Glyph: LongWord; out X, Y: LongInt): Boolean;
var I: LongInt;
begin
  Result := inherited;
  { a table for just that }
  if not FVorg.IsEmpty then
  begin
    Y := EmScaleFY(FVorg.I16(4));
    for I := 0 to LongInt(FVorg.U16(6)) - 1 do
      if FVorg.U16(8 + I * 4) = Glyph then Y := EmScaleFY(FVorg.I16(10 + I * 4));
  end
  { otherwise from the upper edge and the space above it }
  else if not FVmtx.IsEmpty and not FGlyf.IsEmpty then
    Y := EmScaleFY(GlyphData(Glyph).I16(8) + MetricOf(FVmtx, 'vhea', Glyph, 0, True));
end;

{ the box around the glyph }
function TTestFont.GlyphExtents(Glyph: LongWord; out Extents: THbGlyphExtents): Boolean;
var Data: TFontData; X, X2, Y, Y2: LongInt;
begin
  if FGlyf.IsEmpty then Exit(inherited);
  { what the file says, and not the points }
  Extents := Default(THbGlyphExtents);
  Result := LongInt(Glyph) < FGlyphCount;
  Data := GlyphData(Glyph);
  { no outline, so no size }
  if not Result or (Data.U16(0) = 0) then Exit;
  X := Min(Data.I16(2), Data.I16(6));
  X2 := Max(Data.I16(2), Data.I16(6)) - X;
  if not FHmtx.IsEmpty then X := MetricOf(FHmtx, 'hhea', Glyph, X, True);
  Inc(X2, X);
  Y := Max(Data.I16(4), Data.I16(8));
  Y2 := Min(Data.I16(4), Data.I16(8));
  { rounded outwards, so that nothing sticks out }
  Extents.XBearing := Floor(EmFScaleX(X));
  Extents.YBearing := Floor(EmFScaleY(Y));
  Extents.Width := Ceil(EmFScaleX(X2)) - Extents.XBearing;
  Extents.Height := Ceil(EmFScaleY(Y2)) - Extents.YBearing;
end;

{ TShaper }

constructor TShaper.Create;
begin
  FFonts := TDictionary<string, THbFace>.Create;
  FBuffer := THarfBuzzBuffer.Create;
end;

{ the font is not freed with its face }
destructor TShaper.Destroy;
var Face: THbFace; Font: TSkrifaFont;
begin
  for Face in FFonts.Values do
  begin
    Font := Face.Font;
    Face.Free;
    Font.Free;
  end;
  FFonts.Free;
  FBuffer.Free;
  inherited;
end;

{ such as wght=600,wdth=80 }
function SettingsOf(const Text: string): TVariationSettings;
var Part: string; Pair: TArray<string>;
begin
  Result := nil;
  if Text = '-' then Exit;
  for Part in Text.Split([',']) do
  begin
    Pair := Part.Split(['=']);
    Insert(TVariationSetting.Create(HbTag(Pair[0]), StrToFloat(Pair[1])), Result, Length(Result));
  end;
end;

{ a font with its number and settings; read only the first time }
function TShaper.FaceOf(const Name: string; Index: LongInt; const Settings: string): THbFace;
var Stream: TMemoryStream; Bytes: TBytes; Key: string;
begin
  Key := Name + '#' + IntToStr(Index) + '#' + Settings;
  if FFonts.TryGetValue(Key, Result) then Exit;
  Stream := TMemoryStream.Create;
  try
    Stream.LoadFromFile(Name);
    SetLength(Bytes, Stream.Size);
    if Bytes <> nil then Move(Stream.Memory^, Bytes[0], Stream.Size);
  finally
    Stream.Free;
  end;
  Result := THbFace.Create(TSkrifaFont.Create(Bytes, Index, SettingsOf(Settings)));
  FFonts.Add(Key, Result);
end;

{ characters by their numbers }
function CharactersOf(const Text: string): TArray<LongWord>;
var Parts: TArray<string>; I: LongInt;
begin
  Result := nil;
  if Text = '-' then Exit;
  Parts := Text.Split([',']);
  SetLength(Result, Length(Parts));
  for I := 0 to High(Parts) do Result[I] := StrToInt64('$' + Parts[I]);
end;

function TShaper.Shape(const Line: string): string;
var
  Parts, Values: TArray<string>; Font: THbFont; I, Size: LongInt; Before, Text, After: TArray<LongWord>;
  Features: THbFeatures; Output: TStringBuilder;
begin
  { the fields as they are described at the top }
  Parts := Line.Split([#9]);
  FBuffer.Reset;
  Before := CharactersOf(Parts[9]);
  Text := CharactersOf(Parts[10]);
  After := CharactersOf(Parts[11]);
  for I := 0 to High(Text) do FBuffer.Add(Text[I], I);
  FBuffer.ContentType := kHbUnicode;
  { what is before the text is kept backwards, from the text on }
  for I := 0 to Min(Length(Before), FBuffer.kContextLength) - 1 do
  begin
    FBuffer.Context[0, I] := Before[High(Before) - I];
    Inc(FBuffer.ContextLen[0]);
  end;
  for I := 0 to Min(Length(After), FBuffer.kContextLength) - 1 do
  begin
    FBuffer.Context[1, I] := After[I];
    Inc(FBuffer.ContextLen[1]);
  end;
  case Parts[3][1] of
    'l': FBuffer.Direction := kHbLtr;
    'r': FBuffer.Direction := kHbRtl;
    't': FBuffer.Direction := kHbTtb;
    'b': FBuffer.Direction := kHbBtt;
  end;
  if Parts[4] <> '-' then FBuffer.Script := HbScriptOfName(Parts[4]);
  if Parts[5] <> '-' then FBuffer.Language := HbLanguage(Parts[5]);
  FBuffer.ClusterLevel := THbClusterLevel(StrToInt(Parts[6]));
  for I := 0 to Ord(High(THbBufferFlag)) do
    if StrToInt(Parts[7]) shr I and 1 <> 0 then Include(FBuffer.Flags, THbBufferFlag(I));
  { finds out what was not said }
  FBuffer.GuessSegmentProperties;
  Features := nil;
  SetLength(Features, Length(Parts) - 12);
  for I := 0 to High(Features) do
  begin
    Values := Parts[12 + I].Split([',']);
    Features[I] := HbFeature(HbTag(Values[0]), StrToInt64(Values[1]), StrToInt64(Values[2]), StrToInt64(Values[3]));
  end;
  Font := TTestFont.Create(FaceOf(Parts[0], StrToInt(Parts[1]), Parts[8]));
  Output := TStringBuilder.Create;
  try
    Size := StrToInt(Parts[2]);
    { without a size all is in the units of the font }
    if Size <> 0 then Font.SetScale(Size, Size);
    { this is what is tested }
    HbShape(Font, FBuffer, Features);
    for I := 0 to FBuffer.Len - 1 do
    begin
      if I > 0 then Output.Append('|');
      with FBuffer.Info[I], FBuffer.Pos[I] do
        Output.Append(Format('%d,%d,%d,%d,%d,%d,%d', [Codepoint, Cluster, XOffset, YOffset, XAdvance, YAdvance,
          Mask and kHbGlyphFlagsDefined]));
    end;
    Result := Output.ToString;
  finally
    Output.Free;
    Font.Free;
  end;
end;

{ until there are no more lines }
var Shaper: TShaper; Line: string;
begin
  { a division by zero is an infinity, as in C++ }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  Shaper := TShaper.Create;
  while not EOF do
  begin
    ReadLn(Line);
    try
      WriteLn(Shaper.Shape(Line));
    except
      on E: Exception do WriteLn('error: ', E.Message);
    end;
    Flush(Output);
  end;
  Shaper.Free;
end.
