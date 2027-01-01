{ skrifa.variations - fonts whose weight, width or other axes can be set: which
  axes there are, and by how much each setting moves the points of the outlines
  and changes the sizes. After read-fonts 0.39.2's src/tables/variations.rs,
  fvar.rs, avar.rs, gvar.rs, hvar.rs and mvar.rs and skrifa 0.42.1's
  src/variation.rs and src/outline/glyf/deltas.rs, which Chromium 150 has.
  Copyright 2022-2025 the Fontations project. Pascal version copyright (c) 2026
  Andrew Christison. MIT licence, see licences/fontations.txt.

  What is different here:
  - TItemVariationStore.SingleDelta is HarfBuzz's way to compute the same as
    Delta, see harfbuzz.layout. }
unit skrifa.variations;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$Q-}{$R-}

interface

uses skrifa.font_data;

type
  { where on each axis, from -1 to 1, with 14 bits after the point. Empty if it is 0 on all }
  TVariationCoords = TArray<SmallInt>;

  { what a page asks for: the name of the axis, and a value such as 700 }
  TVariationSetting = record
    Tag: LongWord;
    Value: Single;
    class function Create(ATag: LongWord; AValue: Single): TVariationSetting; static;
  end;
  TVariationSettings = TArray<TVariationSetting>;

  TVariationAxis = record
    Tag: LongWord;
    Minimum, Default_, Maximum: TFixed;
    { from -1 to 1 }
    function Normalize(Value: TFixed): TFixed;
  end;

  TVariationAxes = class
  private
    FAxes: TArray<TVariationAxis>;
    FFvar, FAvar: TFontData;
    procedure ApplyAvar(var Coords: array of TFixed);
  public
    constructor Create(const Fvar, Avar: TFontData);
    { of two for the same axis the last one counts }
    function Location(const Settings: TVariationSettings): TVariationCoords;
    { one for each axis, with its default if there is no setting for it }
    function Complete(const Settings: TVariationSettings): TVariationSettings;
    { one of the settings to which the font gives a name }
    function Instance(Index: LongInt): TVariationSettings;
    function InstanceCount: LongInt;
    { False if there is no such axis }
    function Find(Tag: LongWord; out Axis: TVariationAxis): Boolean;
    property Axes: TArray<TVariationAxis> read FAxes;
  end;

  { numbers that change with the settings }
  TItemVariationStore = record
  private
    function RegionData(Outer, Inner: LongWord; out Items: TFontData; out Position: SizeInt): Boolean;
    function RegionScalarF(Region: LongInt; const Coords: TVariationCoords; IsHarfBuzz: Boolean): Single;
  public
    Data: TFontData;
    { how much of what belongs to a part of the axes applies }
    function RegionScalar(Region: LongInt; const Coords: TVariationCoords): TFixed;
    { in whole units }
    function Delta(Outer, Inner: LongWord; const Coords: TVariationCoords): LongInt;
    function DoubleDelta(Outer, Inner: LongWord; const Coords: TVariationCoords): Double;
    function SingleDelta(Outer, Inner: LongWord; const Coords: TVariationCoords): Single;
  end;

  { which of these numbers belongs to what }
  TDeltaSetIndexMap = record
    Data: TFontData;
    function Get(Index: LongWord; out Outer, Inner: LongWord): Boolean;
  end;

  TDeltaPoint = record
    X, Y: TFixed;
  end;
  TDeltaPoints = array of TDeltaPoint;

  { the table gvar }
  TGlyphVariations = class
  private
    FData, FTuples: TFontData;
    FAxisCount, FTupleCount, FGlyphCount: LongInt;
    function DataOf(Glyph: LongWord): TFontData;
  public
    constructor Create(const Gvar: TFontData);
    { by how much its points move. Points are those of the glyph and the four behind them that stand for its sizes, or
      the offsets of its components and the four; Ends has the last point of each contour, and is empty for components.
      False if the data is broken }
    function Deltas(Glyph: LongWord; const Coords: TVariationCoords; const Points: array of TDeltaPoint;
      const Ends: array of LongInt; out Moves: TDeltaPoints): Boolean;
    { only those of the four; PointCount says how many there are before them }
    function PhantomDeltas(Glyph: LongWord; const Coords: TVariationCoords; PointCount: LongInt;
      out Moves: TDeltaPoints): Boolean;
  end;

{ by how much the glyph's number in the table HVAR changes; IndexMap 8 is for the advance width, 12 for the left side
  bearing }
function HvarDelta(const Hvar: TFontData; IndexMap: SizeInt; Glyph: LongWord; const Coords: TVariationCoords): LongInt;
{ the same for a number that belongs to the whole font }
function MvarDelta(const Mvar: TFontData; Tag: LongWord; const Coords: TVariationCoords): LongInt;
{ to the nearest whole number }
function FixedToInt(A: TFixed): LongInt; inline;

implementation

const
  kOne = $10000;
  { of the index of a tuple }
  kEmbeddedPeak = $8000;
  kIntermediate = $4000;
  kPrivatePoints = $2000;
  kIndexMask = $0FFF;
  { of the number of tuples }
  kSharedPoints = $8000;
  { of a run of deltas; both: they have 32 bits }
  kZeroes = $80;
  kWords = $40;
  kRunMask = $3F;

{ to the nearest whole number }
function FixedToInt(A: TFixed): LongInt;
begin
  Result := SarLongInt(A + $8000, 16);
end;

{ 16 bits after the point, and within what fits }
function ToFixed(Value: Double): TFixed;
begin
  Value := Value * kOne;
  if Value >= 0 then Value := Value + 0.5 else Value := Value - 0.5;
  if Value >= High(LongInt) then Result := High(LongInt)
  else if Value <= Low(LongInt) then Result := Low(LongInt)
  else Result := Trunc(Value);
end;

{ A - B, or the nearest number there is }
function Difference(A, B: TFixed): TFixed;
var D: Int64;
begin
  D := Int64(A) - B;
  if D > High(LongInt) then Result := High(LongInt)
  else if D < Low(LongInt) then Result := Low(LongInt)
  else Result := D;
end;

function Clamp(Value, Least, Most: TFixed): TFixed;
begin
  Result := Value;
  if Result > Most then Result := Most;
  if Result < Least then Result := Least;
end;

{ TVariationSetting }

class function TVariationSetting.Create(ATag: LongWord; AValue: Single): TVariationSetting;
begin
  Result.Tag := ATag;
  Result.Value := AValue;
end;

{ TVariationAxis }

function TVariationAxis.Normalize(Value: TFixed): TFixed;
var Most: TFixed;
begin
  { broken fonts can have the ends in the wrong order }
  Most := Maximum;
  if Most < Minimum then Most := Minimum;
  Value := Clamp(Value, Minimum, Most);
  { below the default it is between -1 and 0, above it between 0 and 1 }
  if Value < Default_ then Result := -DivFixed(Difference(Default_, Value), Difference(Default_, Minimum))
  else if Value > Default_ then Result := DivFixed(Difference(Value, Default_), Difference(Most, Default_))
  else Result := 0;
  Result := Clamp(Result, -kOne, kOne);
end;

{ TVariationAxes }

constructor TVariationAxes.Create(const Fvar, Avar: TFontData);
var Start: SizeInt; I, Count, Size: LongInt;
begin
  FFvar := Fvar;
  FAvar := Avar;
  { where the axes begin, how many there are, and how many bytes each has }
  Start := Fvar.U16(4);
  Count := Fvar.U16(8);
  Size := Fvar.U16(10);
  { without them the font has no axes }
  if (Size < 20) or not Fvar.Has(Start, SizeInt(Count) * Size) then Exit;
  SetLength(FAxes, Count);
  for I := 0 to Count - 1 do
  begin
    FAxes[I].Tag := Fvar.U32(Start);
    FAxes[I].Minimum := Fvar.I32(Start + 4);
    FAxes[I].Default_ := Fvar.I32(Start + 8);
    FAxes[I].Maximum := Fvar.I32(Start + 12);
    Inc(Start, Size);
  end;
end;

function TVariationAxes.Find(Tag: LongWord; out Axis: TVariationAxis): Boolean;
begin
  { looks through the few there are }
  for Axis in FAxes do
    if Axis.Tag = Tag then Exit(True);
  Axis := Default(TVariationAxis);
  Result := False;
end;

{ along a line with bends that the font gives for the axis. As HarfBuzz does it, which allows more than one point to
  have the same From }
function MapSegment(const Map: TFontData; Coord: TFixed): TFixed;

  function From(I: LongInt): TFixed;
  begin
    Result := Map.I16(2 + I * 4) * 4;
  end;

  function To_(I: LongInt): TFixed;
  begin
    Result := Map.I16(4 + I * 4) * 4;
  end;

var Count, First, Last, I, J: LongInt;
begin
  { a list of points, each with where it is and where it goes }
  Count := Map.U16(0);
  { with no point nothing changes, and with one all moves by the same }
  if Count = 0 then Exit(Coord);
  if Count = 1 then Exit(Coord - From(0) + To_(0));
  First := 0;
  Last := Count;
  { a second point at one of the ends does not count }
  if (From(0) = -kOne) and (To_(0) = -kOne) and (From(1) = -kOne) then Inc(First);
  if (From(Last - 1) = kOne) and (To_(Last - 1) = kOne) and (From(Last - 2) = kOne) then Dec(Last);
  { is there a point just here? }
  I := First;
  while (I < Last) and (Coord <> From(I)) do Inc(I);
  if I < Last then
  begin
    J := I;
    { the last one with the same place }
    while (J + 1 < Last) and (Coord = From(J + 1)) do Inc(J);
    { one, or the middle one of three }
    if I = J then Exit(To_(I));
    if I + 2 = J then Exit(To_(I + 1));
    { of two, the one farther from 0 on the same side }
    if Coord < 0 then Exit(To_(J));
    if Coord > 0 then Exit(To_(I));
    if Abs(To_(I)) < Abs(To_(J)) then Exit(To_(I)) else Exit(To_(J));
  end;
  { the first point after it }
  I := First;
  while (I < Last) and (Coord >= From(I)) do Inc(I);
  { before the first and after the last the distance stays }
  if I = 0 then Exit(Coord - From(0) + To_(0));
  if I = Last then Exit(Coord - From(Last - 1) + To_(Last - 1));
  { on the line between its neighbours }
  Result := To_(I - 1) + MulDiv(To_(I) - To_(I - 1), Coord - From(I - 1), From(I) - From(I - 1));
end;

function ToCoord(A: TFixed): SmallInt; inline;
begin
  { from 16 bits after the point to 14 }
  Result := SmallInt(SarLongInt(A + 2, 2));
end;

procedure TVariationAxes.ApplyAvar(var Coords: array of TFixed);
var
  I, Size, MapCount: LongInt; Position: SizeInt; Before: TVariationCoords; Map: TDeltaSetIndexMap;
  Store: TItemVariationStore; Outer, Inner: LongWord; Move: Double;
begin
  if FAvar.IsEmpty then Exit;
  Position := 8;
  MapCount := FAvar.U16(6);
  { one list of points for each axis }
  for I := 0 to MapCount - 1 do
  begin
    if not FAvar.Has(Position, 2) then Exit;
    Size := 2 + LongInt(FAvar.U16(Position)) * 4;
    if not FAvar.Has(Position, Size) then Exit;
    if I < Length(Coords) then Coords[I] := MapSegment(FAvar.Slice(Position, Size), Coords[I]);
    Inc(Position, Size);
  end;
  { only version 2 goes on }
  if FAvar.U16(0) < 2 then Exit;
  { version 2: where one axis stands moves others }
  Map.Data := FAvar.At32(Position);
  Store.Data := FAvar.At32(Position + 4);
  if Store.Data.IsEmpty then Exit;
  Before := nil;
  SetLength(Before, Length(Coords));
  { all of them move by where the axes were before }
  for I := 0 to High(Coords) do Before[I] := ToCoord(Coords[I]);
  for I := 0 to High(Coords) do
  begin
    Outer := 0;
    Inner := I;
    { the item that belongs to this axis }
    if not Map.Data.IsEmpty and not Map.Get(I, Outer, Inner) then Continue;
    Move := Store.DoubleDelta(Outer, Inner, Before) * 4;
    if Move >= 0 then Move := Move + 0.5 else Move := Move - 0.5;
    { no axis can leave its range }
    Coords[I] := Clamp(LongInt(Coords[I] + Trunc(Move)), -kOne, kOne);
  end;
end;

function TVariationAxes.Location(const Settings: TVariationSettings): TVariationCoords;
var Coords: array of TFixed; Setting: TVariationSetting; I: LongInt; IsDefault: Boolean;
begin
  Result := nil;
  if FAxes = nil then Exit;
  Coords := nil;
  SetLength(Coords, Length(FAxes));
  { each setting goes to its axis. The others stay at 0 }
  for Setting in Settings do
    for I := 0 to High(FAxes) do
      if FAxes[I].Tag = Setting.Tag then Coords[I] := FAxes[I].Normalize(ToFixed(Setting.Value));
  ApplyAvar(Coords);
  SetLength(Result, Length(Coords));
  { 0 on all axes is the font as it is }
  IsDefault := True;
  for I := 0 to High(Coords) do
  begin
    Result[I] := ToCoord(Coords[I]);
    IsDefault := IsDefault and (Result[I] = 0);
  end;
  if IsDefault then Result := nil;
end;

function TVariationAxes.Complete(const Settings: TVariationSettings): TVariationSettings;
var I: LongInt; Setting: TVariationSetting; Least, Most, Value: Single;
begin
  Result := nil;
  SetLength(Result, Length(FAxes));
  for I := 0 to High(FAxes) do
  begin
    Result[I].Tag := FAxes[I].Tag;
    Value := FixedToSingle(FAxes[I].Default_);
    Least := FixedToSingle(FAxes[I].Minimum);
    Most := FixedToSingle(FAxes[I].Maximum);
    { the last setting for the axis, within its range }
    for Setting in Settings do
      if Setting.Tag = FAxes[I].Tag then
      begin
        Value := Setting.Value;
        if Value < Least then Value := Least;
        if Value > Most then Value := Most;
      end;
    Result[I].Value := Value;
  end;
end;

{ how many of the settings have a name }
function TVariationAxes.InstanceCount: LongInt;
begin
  if FAxes = nil then Result := 0 else Result := FFvar.U16(12);
end;

function TVariationAxes.Instance(Index: LongInt): TVariationSettings;
var Position: SizeInt; I: LongInt;
begin
  Result := nil;
  if (Index < 0) or (Index >= InstanceCount) then Exit;
  { they stand behind the axes, each with the number of its name before it }
  Position := FFvar.U16(4) + SizeInt(Length(FAxes)) * FFvar.U16(10) + SizeInt(Index) * FFvar.U16(14) + 4;
  if not FFvar.Has(Position, Length(FAxes) * 4) then Exit;
  SetLength(Result, Length(FAxes));
  for I := 0 to High(FAxes) do
    Result[I] := TVariationSetting.Create(FAxes[I].Tag, FixedToSingle(FFvar.I32(Position + I * 4)));
end;

{ TItemVariationStore }

function TItemVariationStore.RegionScalar(Region: LongInt; const Coords: TVariationCoords): TFixed;
var Regions: TFontData; Position: SizeInt; I, Count, Start, Peak, Stop, Coord: LongInt;
begin
  { the list of regions: for each axis where it begins, where it is full, and
    where it ends }
  Regions := Data.At32(2);
  Count := Regions.U16(0);
  Position := 4 + SizeInt(Region) * Count * 6;
  if (Region >= Regions.U16(2)) or not Regions.Has(Position, Count * 6) then Exit(0);
  Result := kOne;
  { all axes are multiplied }
  for I := 0 to Count - 1 do
  begin
    Start := Regions.I16(Position) * 4;
    Peak := Regions.I16(Position + 2) * 4;
    Stop := Regions.I16(Position + 4) * 4;
    Inc(Position, 6);
    { an axis that plays no part, or is broken }
    if (Peak = 0) or (Start > Peak) or (Peak > Stop) or (Start < 0) and (Stop > 0) then Continue;
    if I < Length(Coords) then Coord := Coords[I] * 4 else Coord := 0;
    { outside of the region }
    if (Coord < Start) or (Coord > Stop) then Exit(0);
    { on the way up, or down }
    if Coord < Peak then Result := MulDiv(Result, Coord - Start, Peak - Start)
    else if Coord > Peak then Result := MulDiv(Result, Stop - Coord, Stop - Peak);
  end;
end;

function TItemVariationStore.RegionScalarF(Region: LongInt; const Coords: TVariationCoords;
  IsHarfBuzz: Boolean): Single;
var Regions: TFontData; Position: SizeInt; I, Count, Start, Peak, Stop, Coord, Up, Down: LongInt;
begin
  { the same with floating point numbers }
  Regions := Data.At32(2);
  Count := Regions.U16(0);
  Position := 4 + SizeInt(Region) * Count * 6;
  if (Region >= Regions.U16(2)) or not Regions.Has(Position, Count * 6) then Exit(0);
  Result := 1;
  for I := 0 to Count - 1 do
  begin
    Start := Regions.I16(Position);
    Peak := Regions.I16(Position + 2);
    Stop := Regions.I16(Position + 4);
    Inc(Position, 6);
    if (Peak = 0) or (Start > Peak) or (Peak > Stop) or (Start < 0) and (Stop > 0) then Continue;
    if I < Length(Coords) then Coord := Coords[I] else Coord := 0;
    if (Coord < Start) or (Coord > Stop) then Exit(0);
    if Coord = Peak then Continue;
    if Coord < Peak then
    begin
      Up := Coord - Start;
      Down := Peak - Start;
    end
    else begin
      Up := Stop - Coord;
      Down := Stop - Peak;
    end;
    { HarfBuzz divides first, and so rounds in another way }
    if IsHarfBuzz then Result := Result * Single(Single(Up) / Single(Down))
    else Result := Single(Result * Single(Single(Up) / 16384)) / Single(Single(Down) / 16384);
  end;
end;

{ where the numbers are that belong to one item: one for each region. False if there are none }
function TItemVariationStore.RegionData(Outer, Inner: LongWord; out Items: TFontData; out Position: SizeInt): Boolean;
var WordCount, RegionCount, RowSize: LongInt;
begin
  Position := 0;
  Items := TFontData.Create(nil, 0);
  { there is no such part }
  if Outer >= Data.U16(6) then Exit(False);
  Items := Data.At32(8 + SizeInt(Outer) * 4);
  RegionCount := Items.U16(4);
  { how many of the numbers in a row are long ones }
  WordCount := Items.U16(2) and $7FFF;
  if (RegionCount = 0) or (WordCount > RegionCount) or (Inner >= Items.U16(0)) then Exit(False);
  RowSize := RegionCount + WordCount;
  if Items.U16(2) and $8000 <> 0 then RowSize := RowSize * 2;
  { the rows stand behind the list of regions }
  Position := 6 + RegionCount * 2 + SizeInt(Inner) * RowSize;
  Result := Items.Has(Position, RowSize);
end;

{ the I-th of a row }
function NextDelta(const Items: TFontData; I: LongInt; var Position: SizeInt): LongInt;
var IsLong: Boolean;
begin
  { with this bit the numbers have 4 and 2 bytes, else 2 and 1 }
  IsLong := Items.U16(2) and $8000 <> 0;
  { the long ones stand first }
  if (I < Items.U16(2) and $7FFF) then
  begin
    if IsLong then
    begin
      Result := Items.I32(Position);
      Inc(Position, 4);
      Exit;
    end;
  end
  else if not IsLong then
  begin
    Result := Items.I8(Position);
    Inc(Position);
    Exit;
  end;
  { 2 bytes in both cases }
  Result := Items.I16(Position);
  Inc(Position, 2);
end;

function TItemVariationStore.Delta(Outer, Inner: LongWord; const Coords: TVariationCoords): LongInt;
var Items: TFontData; Position: SizeInt; I, D: LongInt; Sum: Int64;
begin
  { FFFF twice means that nothing changes }
  if (Coords = nil) or (Outer = $FFFF) and (Inner = $FFFF) or not RegionData(Outer, Inner, Items, Position) then
    Exit(0);
  Sum := 0;
  { each region adds its number, as far as it applies }
  for I := 0 to LongInt(Items.U16(4)) - 1 do
  begin
    D := NextDelta(Items, I, Position);
    if D <> 0 then Sum := Sum + Int64(D) * RegionScalar(Items.U16(6 + I * 2), Coords);
  end;
  { rounded once, at the end }
  Result := LongInt(SarInt64(Sum + $8000, 16));
end;

function TItemVariationStore.DoubleDelta(Outer, Inner: LongWord; const Coords: TVariationCoords): Double;
var Items: TFontData; Position: SizeInt; I, D: LongInt;
begin
  Result := 0;
  if (Coords = nil) or not RegionData(Outer, Inner, Items, Position) then Exit;
  { the same, but without rounding }
  for I := 0 to LongInt(Items.U16(4)) - 1 do
  begin
    D := NextDelta(Items, I, Position);
    if D <> 0 then Result := Result + D * Double(RegionScalarF(Items.U16(6 + I * 2), Coords, False));
  end;
end;

function TItemVariationStore.SingleDelta(Outer, Inner: LongWord; const Coords: TVariationCoords): Single;
var Items: TFontData; Position: SizeInt; I, D: LongInt;
begin
  Result := 0;
  if (Coords = nil) or not RegionData(Outer, Inner, Items, Position) then Exit;
  for I := 0 to LongInt(Items.U16(4)) - 1 do
  begin
    D := NextDelta(Items, I, Position);
    if D <> 0 then Result := Result + Single(RegionScalarF(Items.U16(6 + I * 2), Coords, True) * D);
  end;
end;

{ TDeltaSetIndexMap }

function TDeltaSetIndexMap.Get(Index: LongWord; out Outer, Inner: LongWord): Boolean;
var Count, Entry: LongWord; Start, Position: SizeInt; Size, Bits: LongInt;
begin
  { without a table the number itself says which part and which row }
  Outer := Index shr 16;
  Inner := Index and $FFFF;
  if Data.U8(0) = 0 then
  begin
    Count := Data.U16(2);
    Start := 4;
  end
  else begin
    Count := Data.U32(2);
    Start := 6;
  end;
  { an empty table changes nothing }
  if Count = 0 then Exit(True);
  { the last entry is for all that follow }
  if Index >= Count then Index := Count - 1;
  { how many bytes an entry has, and how many bits of it are the row }
  Size := (Data.U8(1) and $30) shr 4 + 1;
  Bits := Data.U8(1) and $0F + 1;
  Position := Start + SizeInt(Index) * Size;
  if not Data.Has(Position, Size) then Exit(False);
  case Size of
    1: Entry := Data.U8(Position);
    2: Entry := Data.U16(Position);
    3: Entry := Data.U24(Position);
  else
    Entry := Data.U32(Position);
  end;
  { the part, and the row }
  Outer := (Entry shr Bits) and $FFFF;
  Inner := Entry and (LongWord(1) shl Bits - 1);
  Result := True;
end;

function HvarDelta(const Hvar: TFontData; IndexMap: SizeInt; Glyph: LongWord; const Coords: TVariationCoords): LongInt;
var Store: TItemVariationStore; Map: TDeltaSetIndexMap; Outer, Inner: LongWord;
begin
  { without settings nothing moves }
  if Coords = nil then Exit(0);
  Store.Data := Hvar.At32(4);
  Map.Data := Hvar.At32(IndexMap);
  { without a list each glyph has the row of its number }
  Outer := 0;
  Inner := Glyph and $FFFF;
  if Map.Data.IsEmpty then
  begin
    { only widths can do without }
    if IndexMap <> 8 then Exit(0);
  end
  else if not Map.Get(Glyph, Outer, Inner) then Exit(0);
  Result := Store.Delta(Outer, Inner, Coords);
end;

function MvarDelta(const Mvar: TFontData; Tag: LongWord; const Coords: TVariationCoords): LongInt;
var Lo, Hi, I, Size: LongInt; Position: SizeInt; Store: TItemVariationStore;
begin
  Result := 0;
  if Coords = nil then Exit;
  Size := Mvar.U16(6);
  Lo := 0;
  Hi := Mvar.U16(8);
  { the entries are sorted by name: it is found by halving }
  while Lo < Hi do
  begin
    I := (Lo + Hi) div 2;
    Position := 12 + SizeInt(I) * Size;
    if Tag < Mvar.U32(Position) then Hi := I
    else if Tag > Mvar.U32(Position) then Lo := I + 1
    else
    begin
      Store.Data := Mvar.At16(10);
      Exit(Store.Delta(Mvar.U16(Position + 4), Mvar.U16(Position + 6), Coords));
    end;
  end;
end;

{ TGlyphVariations }

type
  { the numbers of some of the points }
  TPointNumbers = record
    { all of them }
    IsAll: Boolean;
    Items: array of Word;
    function Read(const Data: TFontData; var Position: SizeInt): Boolean;
  end;

function TPointNumbers.Read(const Data: TFontData; var Position: SizeInt): Boolean;
var Count, I, Run, Control, Last: LongInt;
begin
  Items := nil;
  { how many there are, in one byte or two }
  Count := Data.U8(Position);
  Inc(Position);
  if Count and $80 <> 0 then
  begin
    Count := (Count and $7F) shl 8 or Data.U8(Position);
    Inc(Position);
  end;
  { 0 stands for all points }
  IsAll := Count = 0;
  SetLength(Items, Count);
  Last := 0;
  I := 0;
  { runs of numbers, each as the distance from the one before }
  while I < Count do
  begin
    if not Data.Has(Position, 1) then Exit(False);
    Control := Data.U8(Position);
    Inc(Position);
    { the length of the run, and whether it has one byte or two for each }
    for Run := 0 to Control and $7F do
    begin
      if I = Count then Break;
      if Control and $80 <> 0 then
      begin
        Inc(Last, Data.U16(Position));
        Inc(Position, 2);
      end
      else begin
        Inc(Last, Data.U8(Position));
        Inc(Position);
      end;
      { there are no points beyond it }
      if Last > $FFFF then Exit(False);
      Items[I] := Last;
      Inc(I);
    end;
  end;
  Result := True;
end;

{ runs of numbers that have the same number of bytes }
function ReadDeltas(const Data: TFontData; var Position: SizeInt; var Values: array of LongInt): Boolean;
var I, Run, Control, Size: LongInt;
begin
  I := 0;
  while I < Length(Values) do
  begin
    if not Data.Has(Position, 1) then Exit(False);
    Control := Data.U8(Position);
    Inc(Position);
    { the first byte of a run tells its kind and its length }
    case Control and (kZeroes or kWords) of
      0: Size := 1;
      kWords: Size := 2;
      kZeroes: Size := 0;
    else
      Size := 4;
    end;
    Run := Control and kRunMask + 1;
    { a run may not go on beyond the last number }
    if (Run > Length(Values) - I) or not Data.Has(Position, Run * Size) then Exit(False);
    for I := I to I + Run - 1 do
    begin
      { a run of zeros needs no bytes at all }
      case Size of
        0: Values[I] := 0;
        1: Values[I] := Data.I8(Position);
        2: Values[I] := Data.I16(Position);
      else
        Values[I] := Data.I32(Position);
      end;
      Inc(Position, Size);
    end;
    Inc(I);
  end;
  Result := True;
end;

constructor TGlyphVariations.Create(const Gvar: TFontData);
begin
  FData := Gvar;
  FAxisCount := Gvar.U16(4);
  FTupleCount := Gvar.U16(6);
  FTuples := Gvar.At32(8);
  FGlyphCount := Gvar.U16(12);
end;

function TGlyphVariations.DataOf(Glyph: LongWord): TFontData;
var First, Last: SizeInt;
begin
  Result := TFontData.Create(nil, 0);
  { a glyph the table does not know does not move }
  if Glyph >= LongWord(FGlyphCount) then Exit;
  { offsets with 4 bytes, or with 2 and counted in pairs }
  if FData.U16(14) and 1 <> 0 then
  begin
    First := FData.U32(20 + SizeInt(Glyph) * 4);
    Last := FData.U32(24 + SizeInt(Glyph) * 4);
  end
  else begin
    First := SizeInt(FData.U16(20 + SizeInt(Glyph) * 2)) * 2;
    Last := SizeInt(FData.U16(22 + SizeInt(Glyph) * 2)) * 2;
  end;
  if Last > First then Result := FData.Slice(FData.U32(16) + First, Last - First);
end;

{ how much of one set of moves applies, with 16 bits after the point }
function TupleScalar(const Peaks, Starts, Ends: TFontData; const Coords: TVariationCoords): TFixed;
var I, Peak, Coord, Start, Stop: LongInt;
begin
  Result := kOne;
  { all axes are multiplied }
  for I := 0 to Peaks.Size div 2 - 1 do
  begin
    Peak := Peaks.I16(I * 2) * 4;
    { an axis that plays no part here }
    if Peak = 0 then Continue;
    if I < Length(Coords) then Coord := Coords[I] * 4 else Coord := 0;
    { the axis is at its default, so this set does not apply }
    if Coord = 0 then Exit(0);
    if Peak = Coord then Continue;
    { with a region of its own: where it begins and where it ends }
    if not Starts.IsEmpty then
    begin
      Start := Starts.I16(I * 2) * 4;
      Stop := Ends.I16(I * 2) * 4;
      if (Coord <= Start) or (Coord >= Stop) then Exit(0);
      if Coord < Peak then Result := MulDiv(Result, Coord - Start, Peak - Start)
      else Result := MulDiv(Result, Stop - Coord, Stop - Peak);
    end
    { without one it goes from 0 up to the peak }
    else begin
      if (Coord < 0) and (Coord < Peak) or (Coord > 0) and (Coord > Peak) or ((Coord < 0) <> (Peak < 0)) then Exit(0);
      Result := MulDiv(Result, Coord, Peak);
    end;
  end;
end;

{ moves the points from First to Last as the two that have moved, First1 and First2, or in between }
procedure Interpolate(const Points: array of TDeltaPoint; var Moved: TDeltaPoints; First, Last, Ref1, Ref2: LongInt);
var I, A, B: LongInt; In1, In2, Out1, Out2, Scale, V: TFixed;
begin
  if First > Last then Exit;
  A := Ref1;
  B := Ref2;
  { A is the one that is further left }
  if Points[A].X > Points[B].X then
  begin
    A := Ref2;
    B := Ref1;
  end;
  { where they were, and where they are now }
  In1 := Points[A].X;
  In2 := Points[B].X;
  Out1 := Moved[A].X;
  Out2 := Moved[B].X;
  { two at the same place that move apart say nothing about those between }
  if (In1 <> In2) or (Out1 = Out2) then
  begin
    if In1 <> In2 then Scale := DivFixed(Out2 - Out1, In2 - In1) else Scale := 0;
    for I := First to Last do
    begin
      V := Points[I].X;
      { beside them a point moves like the nearer one, and between them in
        proportion }
      if V <= In1 then V := V + (Out1 - In1)
      else if V >= In2 then V := V + (Out2 - In2)
      else V := Out1 + MulFixed(V - In1, Scale);
      Moved[I].X := V;
    end;
  end;
  { the same for Y }
  A := Ref1;
  B := Ref2;
  if Points[A].Y > Points[B].Y then
  begin
    A := Ref2;
    B := Ref1;
  end;
  In1 := Points[A].Y;
  In2 := Points[B].Y;
  Out1 := Moved[A].Y;
  Out2 := Moved[B].Y;
  if (In1 = In2) and (Out1 <> Out2) then Exit;
  if In1 <> In2 then Scale := DivFixed(Out2 - Out1, In2 - In1) else Scale := 0;
  for I := First to Last do
  begin
    V := Points[I].Y;
    if V <= In1 then V := V + (Out1 - In1)
    else if V >= In2 then V := V + (Out2 - In2)
    else V := Out1 + MulFixed(V - In1, Scale);
    Moved[I].Y := V;
  end;
end;

{ moves the points for which the font says nothing with those of their contour for which it does }
procedure InterpolateDeltas(const Points: array of TDeltaPoint; const HasDelta: array of Boolean;
  const Ends: array of LongInt; var Moved: TDeltaPoints);
var Contour, First, Last, I, FirstDelta, Current, J: LongInt; Move: TDeltaPoint;
begin
  I := 0;
  { each contour by itself }
  for Contour := 0 to High(Ends) do
  begin
    First := I;
    Last := Ends[Contour];
    { a contour for which nothing is said stays where it is }
    while (I <= Last) and not HasDelta[I] do Inc(I);
    if I > Last then Continue;
    FirstDelta := I;
    Current := I;
    Inc(I);
    { between two points that have moved lie some that have not }
    while I <= Last do
    begin
      if HasDelta[I] then
      begin
        Interpolate(Points, Moved, Current + 1, I - 1, Current, I);
        Current := I;
      end;
      Inc(I);
    end;
    { only one has moved: all others move by the same }
    if Current = FirstDelta then
    begin
      Move.X := Moved[Current].X - Points[Current].X;
      Move.Y := Moved[Current].Y - Points[Current].Y;
      for J := First to Last do
        if J <> Current then
        begin
          Inc(Moved[J].X, Move.X);
          Inc(Moved[J].Y, Move.Y);
        end;
    end
    { those after the last and before the first lie between these two }
    else begin
      Interpolate(Points, Moved, Current + 1, Last, Current, FirstDelta);
      Interpolate(Points, Moved, First, FirstDelta - 1, Current, FirstDelta);
    end;
  end;
end;

function Scaled(Value: LongInt; Scalar: TFixed): TFixed; inline;
begin
  { 16 bits after the point }
  Result := Value * kOne;
  if Scalar <> kOne then Result := MulFixed(Result, Scalar);
end;

type
  { goes through the sets of moves of a glyph }
  TTupleReader = record
    Header, Body: TFontData;
    Count, AxisCount: LongInt;
    HeaderPosition, BodyPosition: SizeInt;
    Shared: TPointNumbers;
    HasShared: Boolean;
    { of the one at which it is }
    Scalar: TFixed;
    Points: TPointNumbers;
    { its deltas: those for x, then those for y }
    Data: TFontData;
    Position: SizeInt;
    function Start(const AData: TFontData; AnAxisCount: LongInt): Boolean;
    { to the next that applies. False if there is none, or it is broken }
    function Next(const Tuples: TFontData; TupleCount: LongInt; const Coords: TVariationCoords): Boolean;
  end;

function TTupleReader.Start(const AData: TFontData; AnAxisCount: LongInt): Boolean;
begin
  Header := AData;
  AxisCount := AnAxisCount;
  { the first number holds the count, and whether some points are for all sets }
  Count := AData.U16(0) and kIndexMask;
  Body := AData.At16(2);
  HeaderPosition := 4;
  BodyPosition := 0;
  HasShared := AData.U16(0) and kSharedPoints <> 0;
  Result := not Body.IsEmpty and (not HasShared or Shared.Read(Body, BodyPosition));
end;

function TTupleReader.Next(const Tuples: TFontData; TupleCount: LongInt; const Coords: TVariationCoords): Boolean;
var Size, Index: LongInt; TupleSize, At_: SizeInt; Peaks, Starts, Ends: TFontData;
begin
  TupleSize := AxisCount * 2;
  while Count > 0 do
  begin
    Dec(Count);
    { each header has the length of the set and what is in it }
    if not Header.Has(HeaderPosition, 4) then Exit(False);
    Size := Header.U16(HeaderPosition);
    Index := Header.U16(HeaderPosition + 2);
    Inc(HeaderPosition, 4);
    { where it applies in full stands here, or in the list for the whole font }
    if Index and kEmbeddedPeak <> 0 then
    begin
      Peaks := Header.Slice(HeaderPosition, TupleSize);
      Inc(HeaderPosition, TupleSize);
    end
    else if Index and kIndexMask < TupleCount then Peaks := Tuples.Slice((Index and kIndexMask) * TupleSize, TupleSize)
    else Peaks := TFontData.Create(nil, 0);
    Starts := TFontData.Create(nil, 0);
    Ends := Starts;
    { where it begins and where it ends }
    if Index and kIntermediate <> 0 then
    begin
      Starts := Header.Slice(HeaderPosition, TupleSize);
      Ends := Header.Slice(HeaderPosition + TupleSize, TupleSize);
      Inc(HeaderPosition, 2 * TupleSize);
      if Ends.IsEmpty then Exit(False);
    end;
    { the data lie one behind the other, also those that are skipped }
    At_ := BodyPosition;
    Inc(BodyPosition, Size);
    if Peaks.IsEmpty then Continue;
    { does it apply at all? }
    Scalar := TupleScalar(Peaks, Starts, Ends, Coords);
    if Scalar = 0 then Continue;
    Data := Body.Slice(At_, Size);
    if Data.IsEmpty then Exit(False);
    Position := 0;
    { its own points, those for all sets, or every point }
    if Index and kPrivatePoints <> 0 then
    begin
      if not Points.Read(Data, Position) then Exit(False);
    end
    else if HasShared then Points := Shared
    else begin
      Points.IsAll := True;
      Points.Items := nil;
    end;
    Exit(True);
  end;
  Result := False;
end;

function TGlyphVariations.Deltas(Glyph: LongWord; const Coords: TVariationCoords;
  const Points: array of TDeltaPoint; const Ends: array of LongInt; out Moves: TDeltaPoints): Boolean;
var
  Data: TFontData; Reader: TTupleReader; X, Y: array of LongInt; HasDelta: array of Boolean; Moved: TDeltaPoints;
  I, Point, Count: LongInt;
begin
  Moves := nil;
  Count := Length(Points);
  SetLength(Moves, Count);
  Data := DataOf(Glyph);
  { a glyph without changes }
  if Data.IsEmpty then Exit(True);
  Reader := Default(TTupleReader);
  if not Reader.Start(Data, FAxisCount) then Exit(True);
  X := nil;
  Y := nil;
  { each set that applies adds its moves }
  while Reader.Next(FTuples, FTupleCount, Coords) do
  begin
    { one number for each point in the list, for X and then for Y }
    if Reader.Points.IsAll then I := Count else I := Length(Reader.Points.Items);
    SetLength(X, I);
    SetLength(Y, I);
    if not ReadDeltas(Reader.Data, Reader.Position, X) or not ReadDeltas(Reader.Data, Reader.Position, Y) then
      Exit(False);
    { every point has a number of its own }
    if Reader.Points.IsAll then
    begin
      for I := 0 to Count - 1 do
      begin
        Inc(Moves[I].X, Scaled(X[I], Reader.Scalar));
        Inc(Moves[I].Y, Scaled(Y[I], Reader.Scalar));
      end;
      Continue;
    end;
    { components move one by one }
    if Length(Ends) = 0 then
    begin
      for I := 0 to High(X) do
      begin
        Point := Reader.Points.Items[I];
        if Point >= Count then Continue;
        Inc(Moves[Point].X, Scaled(X[I], Reader.Scalar));
        Inc(Moves[Point].Y, Scaled(Y[I], Reader.Scalar));
      end;
      Continue;
    end;
    { those that are not in the list move with those that are }
    HasDelta := nil;
    SetLength(HasDelta, Count);
    Moved := nil;
    SetLength(Moved, Count);
    for I := 0 to Count - 1 do Moved[I] := Points[I];
    for I := 0 to High(X) do
    begin
      Point := Reader.Points.Items[I];
      if Point >= Count then Continue;
      Inc(Moved[Point].X, Scaled(X[I], Reader.Scalar));
      Inc(Moved[Point].Y, Scaled(Y[I], Reader.Scalar));
      HasDelta[Point] := True;
    end;
    { the rest follow their neighbours }
    InterpolateDeltas(Points, HasDelta, Ends, Moved);
    { what this set has moved }
    for I := 0 to Count - 1 do
    begin
      Inc(Moves[I].X, Moved[I].X - Points[I].X);
      Inc(Moves[I].Y, Moved[I].Y - Points[I].Y);
    end;
  end;
  Result := True;
end;

function TGlyphVariations.PhantomDeltas(Glyph: LongWord; const Coords: TVariationCoords; PointCount: LongInt;
  out Moves: TDeltaPoints): Boolean;
var Points: TDeltaPoints; All: TDeltaPoints;
begin
  Moves := nil;
  Points := nil;
  SetLength(Points, PointCount + 4);
  { they belong to no contour, so nothing is put in between }
  Result := Deltas(Glyph, Coords, Points, [], All);
  if Result then Moves := Copy(All, PointCount, 4);
end;

end.
