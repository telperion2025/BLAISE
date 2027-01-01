{ skrifa.cff - the lines and curves of the glyphs in the tables CFF and CFF2,
  which are little programs in the language of PostScript fonts. After read-fonts
  0.39.2's src/ps/cs.rs, num.rs, transform.rs, encoding.rs and src/ps/cff/
  (blend.rs, charset.rs, dict.rs, fd_select.rs, index.rs, stack.rs) and skrifa
  0.42.1's src/outline/cff/mod.rs, which Chromium 150 has. Copyright 2022-2025
  the Fontations project. Pascal version copyright (c) 2026 Andrew Christison. MIT
  licence, see licences/fontations.txt.

  What is different here:
  - The hints that move lines to whole pixels are read over: Chromium does not
    ask for them here.
  - Only what outlines need is read of the lists of settings. Of what is not
    needed it does not matter if it is broken.
  - An accented letter put together of two others finds none in fonts with the
    predefined character sets Expert and ExpertSubset, which have no such
    letters. }
unit skrifa.cff;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$Q-}{$R-}

interface

uses skrifa.font_data, skrifa.font, skrifa.outline, skrifa.variations;

type
  { a list of pieces of data }
  TCffIndex = record
    Count: LongWord;
  private
    FOffsetSize: LongInt;
    FOffsets, FData: TFontData;
    function OffsetOf(Item: LongWord; out Offset: SizeInt): Boolean;
  public
    { false if it is broken }
    function Read(const Data: TFontData; IsCff2: Boolean): Boolean;
    function Get(Item: LongWord; out Data: TFontData): Boolean;
    { all of it, with what stands before }
    function SizeInBytes: SizeInt;
    { what is to be added to the number of a subroutine }
    function Bias: LongInt;
  end;

  TCffMatrix = record
    XX, YX, XY, YY, DX, DY: TFixed;
  end;

  { by how much it is to be divided, too }
  TCffScaledMatrix = record
    IsThere: Boolean;
    Matrix: TCffMatrix;
    Scale: LongInt;
    procedure Normalize;
  end;

  { of a list of settings, and there are several kinds of them }
  TCffDict = record
    Charstrings, FontDicts, FdSelect, Charset, PrivateStart, PrivateEnd, Subroutines, VariationStore: SizeInt;
    HasCharstrings, HasFontDicts, HasFdSelect, HasPrivate, HasSubroutines, HasVariationStore: Boolean;
    StoreIndex: Word;
    Matrix: TCffScaledMatrix;
  end;

  { by how much each change of the font applies, for one part of its table of changes }
  TCffBlend = record
    IsThere: Boolean;
    Store: TItemVariationStore;
    Coords: TVariationCoords;
    Index: LongInt;
    Scalars: array of TFixed;
    function SetIndex(Value: LongInt): Boolean;
  end;

  { what one part of the glyphs has in common }
  TCffSubfont = record
    IsRead, IsValid: Boolean;
    Subroutines: TCffIndex;
    StoreIndex: Word;
    Matrix: TCffMatrix;
    HasMatrix: Boolean;
    { in units of which there are Scale in an em; 0: as the font says }
    Scale: LongInt;
  end;

  TCffOutlines = class
  private
    FFont: TSkrifaFont;
    FTable: TFontData;
    FIsCff2, FIsValid: Boolean;
    FTop: TCffDict;
    FCharstrings, FFontDicts, FGlobal: TCffIndex;
    FBlend: TCffBlend;
    FSubfonts: array of TCffSubfont;
    function ReadTable(IsCff2: Boolean): Boolean;
    function SubfontOf(Glyph: TGlyphID): LongInt;
    procedure ReadSubfont(Index: LongInt; out Subfont: TCffSubfont);
    { for the number of a letter in Adobe's standard encoding }
    function GlyphOfCode(Code: LongInt; out Glyph: LongWord): Boolean;
  public
    constructor Create(Font: TSkrifaFont);
    { false if there is no such glyph, or it is broken }
    function Draw(Glyph: TGlyphID; Size: Single; var Path: TGlyphPath): Boolean;
    property IsValid: Boolean read FIsValid;
  end;

implementation

const
  { how many numbers a program may put down at once }
  kStackSize = 513;
  { how deep subroutines may call each other }
  kNestingLimit = 10;
  { 1, with 16 bits after the point, and the largest whole number such a number
    can have }
  kFixedOne = $10000;
  kIntegerLimit = $7FFF;
  kPowersOfTen: array[0..9] of LongInt = (1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000);
  { which of the standard names a letter of the standard encoding has }
  kStandardEncoding: array[0..255] of Byte = (
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
    17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32,
    33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48,
    49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64,
    65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80,
    81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110,
    0, 111, 112, 113, 114, 0, 115, 116, 117, 118, 119, 120, 121, 122, 0, 123,
    0, 124, 125, 126, 127, 128, 129, 130, 131, 0, 132, 133, 0, 134, 135, 136,
    137, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 138, 0, 139, 0, 0, 0, 0, 140, 141, 142, 143, 0, 0, 0, 0,
    0, 144, 0, 0, 0, 145, 0, 0, 146, 147, 148, 149, 0, 0, 0, 0);

{ how the programs are read }
type
  { numbers, whole ones and those with 16 bits after the point }
  TCffStack = record
    Values: array[0..kStackSize - 1] of LongInt;
    AreFixed: array[0..kStackSize - 1] of Boolean;
    Count: LongInt;
    HasFailed: Boolean;
    procedure Push(Value: LongInt; IsFixed: Boolean);
    { 0 for what is not there }
    function FixedAt(Index: LongInt): TFixed;
    { the same for what is above the last }
    function ArgumentAt(Index: LongInt): TFixed; inline;
    function IntegerAt(Index: LongInt): LongInt;
    function PopInteger: LongInt;
    function PopFixed: TFixed;
    procedure Divide;
    procedure ApplyBlend(const Blend: TCffBlend);
  end;

  { a number that is written with digits: a decimal fraction }
  TDecimal = record
    IsFinished: Boolean;
    { if it is }
    Value: TFixed;
    Number, Sign, Exponent, ExponentAdd, IntegerLength, FractionLength: LongInt;
    { false if the end is missing }
    function Read(const Data: TFontData; var Position: SizeInt): Boolean;
    function ToFixed: TFixed;
    { the result times 10 to the power of Scaling is the number }
    function ToScaled(out Scaling: LongInt): TFixed;
  end;

  { which coordinates each argument of a curve has }
  TPointMode = (kDxDy, kDyDx, kDx, kDy, kDxFirstY, kDLarger);

  { how a program is run, and where the lines go }
  TCharstringRun = record
    Owner: TCffOutlines;
    Subroutines: TCffIndex;
    Blend: TCffBlend;
    Matrix: TCffMatrix;
    HasMatrix: Boolean;
    Scale: TFixed;
    HasScale: Boolean;
    Path: ^TGlyphPath;
    Stack: TCffStack;
    { the first argument not used yet }
    Next: LongInt;
    IsOpen, HasSeenWidth, IsInAccent: Boolean;
    StemCount: LongInt;
    X, Y: TFixed;
    { a line to the point where the contour begins is left out if it is the last, and so is a contour of only a point:
      so the last piece waits here }
    Pending: (kNothing, kPendingMove, kPendingLine, kPendingCurve);
    Waiting: array[0..5] of TFixed;
    IsPathOpen, HasStart: Boolean;
    StartX, StartY: TFixed;
    procedure ToPixels(var AX, AY: TFixed);
    procedure Flush(IsClosing: Boolean);
    procedure SinkMove(AX, AY: TFixed);
    procedure SinkLine(AX, AY: TFixed);
    procedure SinkCurve(X1, Y1, X2, Y2, AX, AY: TFixed);
    procedure SinkClose;
    procedure ClearStack;
    procedure ReadWidth;
    procedure EnsureOpen;
    procedure MoveBy(DX, DY: TFixed);
    procedure LineBy(DX, DY: TFixed);
    procedure Curves(const Modes: array of TPointMode);
    procedure CurveSeries(Op: LongInt);
    procedure ReadStems;
    procedure Accent(Depth: LongInt);
    procedure EndGlyph(Depth: LongInt);
    procedure Call(const Index: TCffIndex; Depth: LongInt);
    { Position is that behind the operator. False if the program ends }
    function Execute(Op: LongInt; const Code: TFontData; var Position: SizeInt; Depth: LongInt): Boolean;
    { it tells if the end of the glyph was there }
    function Run(const Code: TFontData; Depth: LongInt): Boolean;
  end;

{ a whole number that begins with B0. False if it does not, or its end is missing }
function ReadInteger(const Data: TFontData; B0: Byte; var Position: SizeInt; out Value: LongInt): Boolean;
var Size: LongInt;
begin
  { how many bytes follow the first is seen from it }
  Size := 0;
  case B0 of
    { the numbers from -107 to 107 have one byte }
    32..246: Value := B0 - 139;
    { up to 1131, and down to -1131, two bytes }
    247..250:
      begin
        Value := (B0 - 247) * 256 + Data.U8(Position) + 108;
        Size := 1;
      end;
    251..254:
      begin
        Value := -(B0 - 251) * 256 - Data.U8(Position) - 108;
        Size := 1;
      end;
    { two bytes that are the number, or four }
    28:
      begin
        Value := Data.I16(Position);
        Size := 2;
      end;
    29:
      begin
        Value := Data.I32(Position);
        Size := 4;
      end;
  else
    Value := 0;
    Exit(False);
  end;
  Result := Data.Has(Position, Size);
  Inc(Position, Size);
end;

{ TCffIndex }

{ the number of pieces, the size of an offset, the offsets, and then the
  pieces }
function TCffIndex.Read(const Data: TFontData; IsCff2: Boolean): Boolean;
var Start: SizeInt;
begin
  Count := 0;
  FOffsetSize := 0;
  FOffsets := TFontData.Create(nil, 0);
  FData := FOffsets;
  if IsCff2 then Start := 4 else Start := 2;
  if not Data.Has(0, Start) then Exit(False);
  if IsCff2 then Count := Data.U32(0) else Count := Data.U16(0);
  { an empty list ends after its number }
  if Count = 0 then Exit(True);
  FOffsetSize := Data.U8(Start);
  FOffsets := Data.Slice(Start + 1, (SizeInt(Count) + 1) * FOffsetSize);
  Result := not FOffsets.IsEmpty;
  FData := Data.From(Start + 1 + FOffsets.Size);
end;

{ the offsets count from 1, and there is one more than there are pieces }
function TCffIndex.OffsetOf(Item: LongWord; out Offset: SizeInt): Boolean;
begin
  Offset := 0;
  if Item > Count then Exit(False);
  case FOffsetSize of
    1: Offset := FOffsets.U8(Item);
    2: Offset := FOffsets.U16(SizeInt(Item) * 2);
    3: Offset := FOffsets.U24(SizeInt(Item) * 3);
    4: Offset := FOffsets.U32(SizeInt(Item) * 4);
  end;
  Dec(Offset);
  Result := Offset >= 0;
end;

function TCffIndex.Get(Item: LongWord; out Data: TFontData): Boolean;
var First, Last: SizeInt;
begin
  Data := TFontData.Create(nil, 0);
  { a piece ends where the next begins }
  if (Item >= Count) or not OffsetOf(Item, First) or not OffsetOf(Item + 1, Last) then Exit(False);
  Result := FData.Has(First, Last - First);
  if Result then Data := FData.Slice(First, Last - First);
end;

function TCffIndex.SizeInBytes: SizeInt;
var Last: SizeInt;
begin
  if Count = 0 then Exit(2);
  { the last offset is where all ends }
  OffsetOf(Count, Last);
  Result := 3 + FOffsets.Size + Last;
end;

function TCffIndex.Bias: LongInt;
begin
  { so that the most used subroutines have the shortest numbers }
  if Count < 1240 then Result := 107 else if Count < 33900 then Result := 1131 else Result := 32768;
end;

{ TCffBlend }

function TCffBlend.SetIndex(Value: LongInt): Boolean;
var Items: TFontData; I: LongInt;
begin
  { it was asked for already }
  if Value = Index then Exit(True);
  Scalars := nil;
  if Value >= Store.Data.U16(6) then Exit(False);
  { the regions of the design space that this part of the table is about }
  Items := Store.Data.At32(8 + SizeInt(Value) * 4);
  if not Items.Has(6, Items.U16(4) * 2) then Exit(False);
  Index := Value;
  SetLength(Scalars, Items.U16(4));
  { how much of each region applies at the place where the font is }
  for I := 0 to High(Scalars) do Scalars[I] := Store.RegionScalar(Items.U16(6 + I * 2), Coords);
  Result := True;
end;

{ TCffStack }

procedure TCffStack.Push(Value: LongInt; IsFixed: Boolean);
begin
  { too many numbers: the glyph is broken }
  if Count = kStackSize then
  begin
    HasFailed := True;
    Exit;
  end;
  Values[Count] := Value;
  AreFixed[Count] := IsFixed;
  Inc(Count);
end;

function TCffStack.FixedAt(Index: LongInt): TFixed;
begin
  if Index >= kStackSize then Exit(0);
  Result := Values[Index];
  { a whole number gets its 16 bits after the point }
  if not AreFixed[Index] then Result := LongInt(LongWord(Result) shl 16);
end;

function TCffStack.ArgumentAt(Index: LongInt): TFixed;
begin
  if Index < Count then Result := FixedAt(Index) else Result := 0;
end;

function TCffStack.IntegerAt(Index: LongInt): LongInt;
begin
  if Index >= kStackSize then Exit(0);
  Result := Values[Index];
  { a number with a fraction, where only a whole one may be }
  if AreFixed[Index] then HasFailed := True;
end;

function TCffStack.PopInteger: LongInt;
begin
  if Count > 0 then Dec(Count);
  Result := IntegerAt(Count);
end;

function TCffStack.PopFixed: TFixed;
begin
  if Count > 0 then Dec(Count);
  Result := FixedAt(Count);
end;

procedure TCffStack.Divide;
var A, B: TFixed;
begin
  B := PopFixed;
  A := PopFixed;
  Push(DivFixed(A, B), True);
end;

{ There are N numbers, then for each of them what each change adds to it, and N }
procedure TCffStack.ApplyBlend(const Blend: TCffBlend);
var Targets, Regions, Start, I, Region: LongInt;
begin
  Targets := PopInteger;
  Regions := Length(Blend.Scalars);
  { so many numbers cannot be there }
  if HasFailed or (Targets < 0) or (Targets > Count) or (Int64(Targets) * (Regions + 1) > Count) then
  begin
    HasFailed := True;
    Exit;
  end;
  Start := Count - Targets * (Regions + 1);
  { all are brought to the same form }
  for I := Start to Count - 1 do
  begin
    Values[I] := FixedAt(I);
    AreFixed[I] := True;
  end;
  { the changes of each region, as far as it applies, are added to the numbers }
  for Region := 0 to Regions - 1 do
    if Blend.Scalars[Region] <> 0 then
      for I := 0 to Targets - 1 do
        Inc(Values[Start + I], MulFixed(Values[Start + Targets + Regions * I + Region], Blend.Scalars[Region]));
  { only the numbers themselves are left }
  Count := Start + Targets;
end;

{ TDecimal }

function TDecimal.Read(const Data: TFontData; var Position: SizeInt): Boolean;
{ beyond it one digit more would not fit }
const kLimit = $CCCCCCC;
var
  Phase: (kInteger, kFraction, kExponent);
  Nibble, Half, ExponentSign: LongInt;
begin
  { begin with 0 before the point }
  IsFinished := False;
  Value := 0;
  Number := 0;
  Sign := 1;
  Exponent := 0;
  ExponentAdd := 0;
  IntegerLength := 0;
  FractionLength := 0;
  Phase := kInteger;
  ExponentSign := 1;
  { each byte has two digits of 4 bits. The special ones are point, exponent,
    minus and end }
  while True do
  begin
    if not Data.Has(Position, 1) then Exit(False);
    for Half := 0 to 1 do
    begin
      if Half = 0 then Nibble := Data.U8(Position) shr 4 else Nibble := Data.U8(Position) and 15;
      case Phase of
        kInteger:
          case Nibble of
            0..9:
              { a digit that does not fit counts as a power of ten }
              if Number >= kLimit then Inc(ExponentAdd)
              else if (Nibble <> 0) or (Number <> 0) then
              begin
                Number := Number * 10 + Nibble;
                Inc(IntegerLength);
              end;
            14: Sign := -1;
            10: Phase := kFraction;
            11: Phase := kExponent;
            12:
              begin
                Phase := kExponent;
                ExponentSign := -1;
              end;
          { the end of the number }
          else
            Inc(Position);
            Exit(True);
          end;
        kFraction:
          case Nibble of
            0..9:
              { zeros behind the point before the first digit only move the
                point }
              if (Nibble = 0) and (Number = 0) then Dec(ExponentAdd)
              else if (Number < kLimit) and (FractionLength < 9) then
              begin
                Number := Number * 10 + Nibble;
                Inc(FractionLength);
              end;
            11: Phase := kExponent;
            12:
              begin
                Phase := kExponent;
                ExponentSign := -1;
              end;
          else
            Inc(Position);
            Exit(True);
          end;
        { the exponent ends with anything that is no digit }
        kExponent:
          if Nibble > 9 then
          begin
            Inc(Position);
            Exponent := Exponent * ExponentSign;
            Exit(True);
          end
          else if Exponent > 1000 then
          begin
            { too large, or too small. What follows is no longer read as part of it }
            Inc(Position);
            IsFinished := True;
            if ExponentSign > 0 then Value := High(LongInt);
            Exit(True);
          end
          else Exponent := Exponent * 10 + Nibble;
      end;
    end;
    Inc(Position);
  end;
end;

{ the number as it can be used, with 16 bits after the point }
function TDecimal.ToFixed: TFixed;
var N, Integers, Fractions, Power: LongInt;
begin
  if IsFinished then Exit(Value);
  if Number = 0 then Exit(0);
  N := Number;
  { how many digits are before the point, and how many behind it }
  Integers := IntegerLength + Exponent + ExponentAdd;
  Fractions := FractionLength - Exponent - ExponentAdd;
  { too large, or nearly 0 }
  if Integers > 5 then Exit(High(LongInt));
  if Integers < -5 then Exit(0);
  { digits that would be lost anyway are taken away first }
  if Integers < 0 then
  begin
    N := N div kPowersOfTen[-Integers];
    Inc(Fractions, Integers);
  end;
  if Fractions = 10 then
  begin
    N := N div 10;
    Dec(Fractions);
  end;
  { with a fraction it is divided by a power of ten }
  if Fractions > 0 then
  begin
    Power := kPowersOfTen[Fractions];
    if N div Power > kIntegerLimit then Result := 0 else Result := DivFixed(N, Power);
  end
  { without one it is multiplied }
  else begin
    N := N * kPowersOfTen[-Fractions];
    if N > kIntegerLimit then Exit(High(LongInt));
    Result := N shl 16;
  end;
  Result := Result * Sign;
end;

{ the numbers of a matrix are often as small as 0.001: this keeps as many digits
  as possible }
function TDecimal.ToScaled(out Scaling: LongInt): TFixed;
var N, Power, Digits, NewDigits: LongInt;
begin
  Scaling := 0;
  if IsFinished then Exit(Value);
  if Number = 0 then Exit(0);
  N := Number;
  Digits := FractionLength + IntegerLength;
  Power := Exponent + ExponentAdd + IntegerLength;
  { all digits fit }
  if Digits <= 5 then
  begin
    if N > kIntegerLimit then
    begin
      Result := DivFixed(N, 10);
      Scaling := Power - Digits + 1;
    end
    { as many zeros are added as there is room for }
    else begin
      NewDigits := Power;
      if NewDigits > 5 then NewDigits := 5;
      if (Power > 0) and (NewDigits > Digits) then
      begin
        Dec(Power, NewDigits);
        N := N * kPowersOfTen[NewDigits - Digits];
        if N > kIntegerLimit then
        begin
          N := N div 10;
          Inc(Power);
        end;
      end
      else Dec(Power, Digits);
      Result := N shl 16;
      Scaling := Power;
    end;
  end
  { only the first four digits fit, or the first five }
  else if N div kPowersOfTen[Digits - 5] > kIntegerLimit then
  begin
    Result := DivFixed(N, kPowersOfTen[Digits - 4]);
    Scaling := Power - 4;
  end
  else begin
    Result := DivFixed(N, kPowersOfTen[Digits - 5]);
    Scaling := Power - 5;
  end;
  Result := Result * Sign;
end;

{ the matrix }

{ Scaling: by which power of ten the result is to be multiplied }
function ReadScaled(const Data: TFontData; var Position: SizeInt; out Value: TFixed; out Scaling: LongInt): Boolean;
var B0: Byte; Decimal: TDecimal; Number, I, Digits: LongInt;
begin
  Value := 0;
  Scaling := 0;
  if not Data.Has(Position, 1) then Exit(False);
  B0 := Data.U8(Position);
  Inc(Position);
  { a number written with digits }
  if B0 = 30 then
  begin
    Result := Decimal.Read(Data, Position);
    if Result then Value := Decimal.ToScaled(Scaling);
    Exit;
  end;
  Result := ReadInteger(Data, B0, Position, Number);
  if not Result then Exit;
  { a whole number that fits needs no power of ten }
  if Number <= kIntegerLimit then
  begin
    Value := Number shl 16;
    Exit;
  end;
  { of a larger one the digits are counted, so that it can be divided by
    enough }
  Digits := 10;
  for I := 5 to 9 do
    if Number < kPowersOfTen[I] then
    begin
      Digits := I;
      Break;
    end;
  if Number - kPowersOfTen[Digits - 5] > kIntegerLimit then Scaling := Digits - 4 else Scaling := Digits - 5;
  Value := DivFixed(Number, kPowersOfTen[Scaling]);
end;

{ that nothing is left of a letter, or only a line }
function IsDegenerate(const M: TCffMatrix): Boolean;
var XX, YX, XY, YY, All: Int64; Shift: LongInt;
begin
  XX := M.XX;
  YX := M.YX;
  XY := M.XY;
  YY := M.YY;
  { the largest of the four, roughly }
  All := Abs(XX) or Abs(YX) or Abs(XY) or Abs(YY);
  if (All = 0) or (All > $7FFFFFFF) then Exit(True);
  { they are made small enough so that their squares fit }
  Shift := LongInt(BsrDWord(LongWord(All))) - 12;
  if Shift > 0 then
  begin
    XX := SarInt64(XX, Shift);
    YX := SarInt64(YX, Shift);
    XY := SarInt64(XY, Shift);
    YY := SarInt64(YY, Shift);
  end;
  { the area is small, compared to the squares of the lengths }
  Result := 32 * Abs(XX * YY - XY * YX) <= XX * XX + XY * XY + YX * YX + YY * YY;
end;

function ReadMatrix(const Data: TFontData; Position: SizeInt; out Made: TCffScaledMatrix): Boolean;
var
  Values, Scalings: array[0..5] of LongInt;
  I, Most, Least, Divisor, Half: LongInt;
begin
  Made := Default(TCffScaledMatrix);
  Most := Low(LongInt);
  Least := High(LongInt);
  { six numbers, each with a power of ten of its own }
  for I := 0 to 5 do
  begin
    if not ReadScaled(Data, Position, TFixed(Values[I]), Scalings[I]) then Exit(False);
    if Values[I] = 0 then Continue;
    { the largest and the smallest power }
    if Scalings[I] > Most then Most := Scalings[I];
    if Scalings[I] < Least then Least := Scalings[I];
  end;
  { those that are too far apart have no common power }
  if (Most < -9) or (Most > 0) or (Int64(Most) - Least > 9) then Exit(False);
  { all get the largest one, rounded }
  for I := 0 to 5 do
  begin
    if Values[I] = 0 then Continue;
    Divisor := kPowersOfTen[Most - Scalings[I]];
    { half is added first, but not so that it is too large }
    Half := Divisor shr 1;
    if Values[I] < 0 then
    begin
      if Low(LongInt) + Half < Values[I] then Dec(Values[I], Half) else Values[I] := Low(LongInt);
    end
    else if High(LongInt) - Half > Values[I] then Inc(Values[I], Half)
    else Values[I] := High(LongInt);
    Values[I] := Values[I] div Divisor;
  end;
  Made.Matrix.XX := Values[0];
  Made.Matrix.YX := Values[1];
  Made.Matrix.XY := Values[2];
  Made.Matrix.YY := Values[3];
  Made.Matrix.DX := Values[4];
  Made.Matrix.DY := Values[5];
  { the em is the inverse of that power }
  Made.Scale := kPowersOfTen[-Most];
  Made.IsThere := not IsDegenerate(Made.Matrix);
  Result := Made.IsThere;
end;

{ so that heights stay as they are }
procedure TCffScaledMatrix.Normalize;
var Factor: TFixed;
begin
  Factor := Matrix.YY;
  { it is the number that heights are multiplied by }
  if Factor = 0 then Factor := Matrix.YX;
  Factor := Abs(Factor);
  { the em takes over that factor }
  if Factor <> kFixedOne then
  begin
    Scale := DivFixed(Scale, Factor);
    Matrix.XX := DivFixed(Matrix.XX, Factor);
    Matrix.YX := DivFixed(Matrix.YX, Factor);
    Matrix.XY := DivFixed(Matrix.XY, Factor);
    Matrix.YY := DivFixed(Matrix.YY, Factor);
    Matrix.DX := DivFixed(Matrix.DX, Factor);
    Matrix.DY := DivFixed(Matrix.DY, Factor);
  end;
  { the shift is in whole units }
  Matrix.DX := SarLongInt(Matrix.DX, 16);
  Matrix.DY := SarLongInt(Matrix.DY, 16);
end;

{ the matrix of a part of the font, and then that of all of it }
function Combine(const A, B: TCffMatrix; Scale: LongInt): TCffMatrix;
var By: TFixed;
begin
  By := Scale shl 16;
  Result.XX := MulDiv(A.XX, B.XX, By) + MulDiv(A.XY, B.YX, By);
  Result.YX := MulDiv(A.YX, B.XX, By) + MulDiv(A.YY, B.YX, By);
  Result.XY := MulDiv(A.XX, B.XY, By) + MulDiv(A.XY, B.YY, By);
  Result.YY := MulDiv(A.YX, B.XY, By) + MulDiv(A.YY, B.YY, By);
  Result.DX := MulDiv(B.DX, A.XX, By) + MulDiv(B.DY, A.XY, By);
  Result.DY := MulDiv(B.DX, A.YX, By) + MulDiv(B.DY, A.YY, By);
end;

{ a matrix that changes nothing need not be applied }
function IsIdentity(const M: TCffMatrix): Boolean;
begin
  Result := (M.XX = kFixedOne) and (M.YY = kFixedOne) and (M.XY = 0) and (M.YX = 0) and (M.DX = 0) and (M.DY = 0);
end;

{ the lists of settings: numbers, and after them what they are for }

function ReadDict(const Data: TFontData; Blend: TCffBlend; out Dict: TCffDict): Boolean;
const
  { the operators; those after a 12 are 256 more }
  kCharset = 15;
  kCharstrings = 17;
  kPrivate = 18;
  kSubroutines = 19;
  kStoreIndex = 22;
  kBlend = 23;
  kVariationStore = 24;
  kLastOperator = 24;
  kFontMatrix = 256 + 7;
  kFdArray = 256 + 36;
  kFdSelect = 256 + 37;
var
  Stack: TCffStack;
  Position, LastEntry: SizeInt;
  Op, Number: LongInt;
  Decimal: TDecimal;
  Matrix: TCffScaledMatrix;
begin
  Dict := Default(TCffDict);
  FillChar(Stack, SizeOf(Stack), 0);
  Position := 0;
  LastEntry := 0;
  { each byte is a number or begins one, or it is an operator }
  while Data.Has(Position, 1) do
  begin
    Op := Data.U8(Position);
    Inc(Position);
    if (Op in [28, 29]) or (Op in [32..254]) then
    begin
      if not ReadInteger(Data, Op, Position, Number) then Exit(False);
      Stack.Push(Number, False);
      if Stack.HasFailed then Exit(False);
      Continue;
    end;
    { a number written with digits }
    if Op = 30 then
    begin
      if not Decimal.Read(Data, Position) then Exit(False);
      Stack.Push(Decimal.ToFixed, True);
      if Stack.HasFailed then Exit(False);
      Continue;
    end;
    { these operators have two bytes }
    if Op = 12 then
    begin
      if not Data.Has(Position, 1) then Exit(False);
      Op := 256 + Data.U8(Position);
      Inc(Position);
    end;
    { only the settings of CFF2 may depend on the axes }
    if (Op = kBlend) or (Op = kStoreIndex) then
    begin
      if not Blend.IsThere then Exit(False);
      { the numbers before it are changed for the settings of the font }
      if Op = kBlend then
      begin
        Stack.ApplyBlend(Blend);
        if Stack.HasFailed then Exit(False);
        Continue;
      end;
      { it chooses the part of the table of changes }
      Number := Word(Stack.IntegerAt(0));
      if Stack.HasFailed or not Blend.SetIndex(Number) then Exit(False);
    end;
    { what is needed is kept: mostly offsets }
    case Op of
      kFontMatrix:
        begin
          { its numbers are read once more, with more digits }
          Stack.Count := 0;
          if ReadMatrix(Data, LastEntry, Matrix) then Dict.Matrix := Matrix;
          Continue;
        end;
      kCharset: Dict.Charset := Stack.PopInteger;
      kCharstrings:
        begin
          Dict.Charstrings := Stack.PopInteger;
          Dict.HasCharstrings := True;
        end;
      { the size and the offset of the private settings }
      kPrivate:
        begin
          Dict.PrivateStart := LongWord(Stack.IntegerAt(1));
          Dict.PrivateEnd := Dict.PrivateStart + LongWord(Stack.IntegerAt(0));
          Dict.HasPrivate := True;
        end;
      kSubroutines:
        begin
          Dict.Subroutines := Stack.PopInteger;
          Dict.HasSubroutines := True;
        end;
      kStoreIndex: Dict.StoreIndex := Word(Stack.PopInteger);
      kVariationStore:
        begin
          Dict.VariationStore := Stack.PopInteger;
          Dict.HasVariationStore := True;
        end;
      kFdArray:
        begin
          Dict.FontDicts := Stack.PopInteger;
          Dict.HasFontDicts := True;
        end;
      kFdSelect:
        begin
          Dict.FdSelect := Stack.PopInteger;
          Dict.HasFdSelect := True;
        end;
    end;
    if Stack.HasFailed then Exit(False);
    Stack.Count := 0;
    { where the numbers of the next operator begin, for the matrix }
    if (Op <= kLastOperator) or (Op >= 256) and (Op - 256 in [0..14, 17..23, 30..38]) then LastEntry := Position;
  end;
  Result := True;
end;

{ TCffOutlines }

{ the newer format goes first }
constructor TCffOutlines.Create(Font: TSkrifaFont);
begin
  FFont := Font;
  FIsValid := not Font.Head.IsEmpty and (ReadTable(True) or ReadTable(False));
end;

function TCffOutlines.ReadTable(IsCff2: Boolean): Boolean;
var
  Names, Dicts, Strings: TCffIndex;
  Data, Top: TFontData;
  Position: SizeInt;
  None: TCffBlend;
begin
  FIsCff2 := IsCff2;
  if IsCff2 then FTable := FFont.Table('CFF2') else FTable := FFont.Table('CFF ');
  if FTable.IsEmpty then Exit(False);
  { the length of the header }
  Position := FTable.U8(2);
  { CFF2 has its settings right after the header, and their length in it }
  if IsCff2 then
  begin
    if not FTable.Has(Position, FTable.U16(3)) then Exit(False);
    Top := FTable.Slice(Position, FTable.U16(3));
    Inc(Position, Top.Size);
  end
  { CFF has three lists before: names, settings and texts }
  else begin
    if not Names.Read(FTable.From(Position), False) then Exit(False);
    Inc(Position, Names.SizeInBytes);
    if not Dicts.Read(FTable.From(Position), False) or not Dicts.Get(0, Top) then Exit(False);
    Inc(Position, Dicts.SizeInBytes);
    if not Strings.Read(FTable.From(Position), False) then Exit(False);
    Inc(Position, Strings.SizeInBytes);
  end;
  { the subroutines for all glyphs }
  if not FGlobal.Read(FTable.From(Position), IsCff2) then Exit(False);
  None := Default(TCffBlend);
  { the settings of the whole font }
  if not ReadDict(Top, None, FTop) then Exit(False);
  FCharstrings.Count := 0;
  FFontDicts.Count := 0;
  { the programs, one for each glyph }
  if FTop.HasCharstrings and not FCharstrings.Read(FTable.From(FTop.Charstrings), IsCff2) then Exit(False);
  { the settings of the parts, in fonts with very many glyphs }
  if FTop.HasFontDicts and not FFontDicts.Read(FTable.From(FTop.FontDicts), IsCff2) then Exit(False);
  if FTop.Matrix.IsThere then FTop.Matrix.Normalize;
  FBlend := None;
  { the table of changes, for fonts with axes }
  if IsCff2 and FTop.HasVariationStore then
  begin
    { its length stands before it }
    Data := FTable.From(FTop.VariationStore + 2);
    if Data.IsEmpty then Exit(False);
    FBlend.IsThere := True;
    FBlend.Store.Data := Data;
    FBlend.Coords := FFont.Coords;
    FBlend.Index := -1;
  end;
  { without parts there is one }
  if FFontDicts.Count = 0 then SetLength(FSubfonts, 1) else SetLength(FSubfonts, FFontDicts.Count and $FFFF);
  Result := True;
end;

function TCffOutlines.SubfontOf(Glyph: TGlyphID): LongInt;
var Data: TFontData; Low, High, Middle, First, Size: LongInt;
begin
  Result := 0;
  { all glyphs belong to the only part }
  if not FTop.HasFdSelect then Exit;
  Data := FTable.From(FTop.FdSelect);
  { a table with a byte for each glyph, or one with ranges in two sizes }
  case Data.U8(0) of
    0: Exit(Data.U8(1 + SizeInt(Glyph)));
    3:
      begin
        First := 3;
        Size := 3;
        High := Data.U16(1) - 1;
      end;
    4:
      begin
        First := 5;
        Size := 6;
        High := LongInt(Data.U32(1)) - 1;
      end;
  else
    Exit;
  end;
  { the last part that does not begin after the glyph }
  Low := 0;
  { it is found by halving }
  while Low < High do
  begin
    Middle := Low + (High - Low + 1) div 2;
    if Size = 3 then
    begin
      if Data.U16(First + SizeInt(Middle) * 3) <= Glyph then Low := Middle else High := Middle - 1;
    end
    else if Data.U32(First + SizeInt(Middle) * 6) <= Glyph then Low := Middle
    else High := Middle - 1;
  end;
  { the part stands behind the first glyph of the range }
  if Size = 3 then Result := Data.U8(First + SizeInt(Low) * 3 + 2) else Result := Data.U16(First + SizeInt(Low) * 6 +
    4);
end;

procedure TCffOutlines.ReadSubfont(Index: LongInt; out Subfont: TCffSubfont);
var
  Data: TFontData;
  Dict, PrivateDict: TCffDict;
  Blend, None: TCffBlend;
  Matrix: TCffScaledMatrix;
  Scaling: LongInt;
begin
  Subfont := Default(TCffSubfont);
  { it is done only once, even if it fails }
  Subfont.IsRead := True;
  None := Default(TCffBlend);
  { the part has settings of its own }
  if FFontDicts.Count > 0 then
  begin
    if not FFontDicts.Get(Index, Data) or not ReadDict(Data, None, Dict) or not Dict.HasPrivate then Exit;
  end
  { or those of the whole font are used }
  else begin
    Dict := FTop;
    Dict.Matrix.IsThere := False;
  end;
  Blend := FBlend;
  { the changes that apply if the program does not choose others }
  if Blend.IsThere and not Blend.SetIndex(0) then Exit;
  { the private settings must lie within the table }
  if (Dict.PrivateEnd < Dict.PrivateStart) or not FTable.Has(Dict.PrivateStart,
    Dict.PrivateEnd - Dict.PrivateStart) then
    Exit;
  if not ReadDict(FTable.Slice(Dict.PrivateStart, Dict.PrivateEnd - Dict.PrivateStart), Blend, PrivateDict) then Exit;
  Subfont.StoreIndex := PrivateDict.StoreIndex;
  { the subroutines for the glyphs of this part. Their place counts from the
    private settings }
  if PrivateDict.HasSubroutines and
    not Subfont.Subroutines.Read(FTable.From(Dict.PrivateStart + PrivateDict.Subroutines), FIsCff2) then Exit;
  Subfont.IsValid := True;
  { the matrix of the font and that of the part, or one of them }
  Matrix := FTop.Matrix;
  if not Matrix.IsThere then
  begin
    Matrix := Dict.Matrix;
    if Matrix.IsThere then Matrix.Normalize;
  end
  { both: they are multiplied }
  else if Dict.Matrix.IsThere then
  begin
    Scaling := 1;
    if (Matrix.Scale > 1) and (Dict.Matrix.Scale > 1) then
      if Matrix.Scale < Dict.Matrix.Scale then Scaling := Matrix.Scale else Scaling := Dict.Matrix.Scale;
    Matrix.Matrix := Combine(FTop.Matrix.Matrix, Dict.Matrix.Matrix, Scaling);
    Matrix.Scale := MulDiv(Dict.Matrix.Scale, FTop.Matrix.Scale, Scaling);
    Matrix.Normalize;
  end;
  { no matrix: the units are those of the font }
  if not Matrix.IsThere then Exit;
  { a matrix whose em is another than that of the font }
  if Matrix.Scale <> FFont.UnitsPerEm then Subfont.Scale := Matrix.Scale;
  Subfont.Matrix := Matrix.Matrix;
  Subfont.HasMatrix := not IsIdentity(Matrix.Matrix);
end;

function TCffOutlines.GlyphOfCode(Code: LongInt; out Glyph: LongWord): Boolean;
var Data: TFontData; Position: SizeInt; Name, First, More, Format: LongInt;
begin
  Glyph := 0;
  if (Code < 0) or (Code > 255) then Exit(False);
  { the number of the name }
  Name := kStandardEncoding[Code];
  if Name = 0 then Exit(True);
  { the first character set is in the order of the names }
  if FTop.Charset = 0 then
  begin
    Glyph := Name;
    Exit(True);
  end;
  { Expert and ExpertSubset have no such letters }
  if FTop.Charset < 3 then Exit(False);
  { a set of its own: names one by one, or ranges of them }
  Data := FTable.From(FTop.Charset);
  Format := Data.U8(0);
  if Format > 2 then Exit(False);
  Position := 1;
  Glyph := 1;
  { glyph 0 has no name, so it begins with 1 }
  while (Glyph < FCharstrings.Count) and Data.Has(Position, 2 + Format) do
  begin
    First := Data.U16(Position);
    Inc(Position, 2);
    More := 0;
    if Format = 1 then More := Data.U8(Position) else if Format = 2 then More := Data.U16(Position);
    Inc(Position, Format);
    { the name is in this range }
    if (Name >= First) and (Name <= First + More) then
    begin
      Inc(Glyph, Name - First);
      Exit(True);
    end;
    Inc(Glyph, More + 1);
  end;
  Result := False;
end;

{ it runs the program of the glyph }
function TCffOutlines.Draw(Glyph: TGlyphID; Size: Single; var Path: TGlyphPath): Boolean;
var
  Index: LongInt;
  Code: TFontData;
  { this is large }
  Run: ^TCharstringRun;
begin
  if not FIsValid or not FCharstrings.Get(Glyph, Code) then Exit(False);
  Index := SubfontOf(Glyph);
  if Index > High(FSubfonts) then Exit(False);
  { a part is read when its first glyph is drawn }
  if not FSubfonts[Index].IsRead then ReadSubfont(Index, FSubfonts[Index]);
  if not FSubfonts[Index].IsValid then Exit(False);
  New(Run);
  Run^ := Default(TCharstringRun);
  { all that the program needs is set }
  Run^.Owner := Self;
  Run^.Path := @Path;
  Run^.Blend := FBlend;
  Run^.Subroutines := FSubfonts[Index].Subroutines;
  Run^.Matrix := FSubfonts[Index].Matrix;
  Run^.HasMatrix := FSubfonts[Index].HasMatrix;
  Run^.HasScale := FFont.UnitsPerEm > 0;
  if Run^.HasScale then Run^.Scale := FFont.FixedScale(Size);
  { the matrix has another em, so the scale is another too }
  if FSubfonts[Index].Scale <> 0 then
  begin
    if not Run^.HasScale then Run^.Scale := 64 shl 16;
    Run^.HasScale := True;
    Run^.Scale := MulDiv(Run^.Scale, FFont.UnitsPerEm, FSubfonts[Index].Scale);
  end;
  { the changes for the settings of the font }
  Result := not Run^.Blend.IsThere or Run^.Blend.SetIndex(FSubfonts[Index].StoreIndex);
  if Result then
  begin
    { a program without an operator for its end }
    if not Run^.Run(Code, 0) and not Run^.Stack.HasFailed then Run^.EndGlyph(0);
    { the last contour is closed }
    if Run^.IsOpen then Run^.SinkClose;
    Run^.SinkClose;
    { a glyph that is broken is not drawn at all }
    Result := not Run^.Stack.HasFailed;
  end;
  Dispose(Run);
end;

{ TCharstringRun: where the lines go }

{ from units of the font to pixels }
procedure TCharstringRun.ToPixels(var AX, AY: TFixed);
var BX, BY: TFixed;
begin
  { whole units, as FreeType does it: the fraction is cut off }
  BX := SarLongInt(MulFixed(AX, $400), 10);
  BY := SarLongInt(MulFixed(AY, $400), 10);
  AX := BX;
  AY := BY;
  if HasMatrix then
  begin
    AX := MulFixed(Matrix.XX, BX) + MulFixed(Matrix.XY, BY) + Matrix.DX;
    AY := MulFixed(Matrix.YX, BX) + MulFixed(Matrix.YY, BY) + Matrix.DY;
  end;
  { the size, in pixels with 6 bits after the point }
  if HasScale then
  begin
    AX := MulFixed(AX, Scale) shl 10;
    AY := MulFixed(AY, Scale) shl 10;
  end
  else begin
    AX := AX shl 16;
    AY := AY shl 16;
  end;
end;

{ writes the piece that waits }
procedure TCharstringRun.Flush(IsClosing: Boolean);
begin
  case Pending of
    kPendingMove:
      { a contour begins only when something follows }
      if not IsClosing then
      begin
        IsPathOpen := True;
        Path^.MoveTo(FixedToSingle(Waiting[0]), FixedToSingle(Waiting[1]));
        HasStart := True;
        StartX := Waiting[0];
        StartY := Waiting[1];
      end;
    kPendingLine:
      { the last line back to the beginning is left out, since closing draws
        it }
      if not IsClosing or not HasStart or (StartX <> Waiting[0]) or (StartY <> Waiting[1]) then
        Path^.LineTo(FixedToSingle(Waiting[0]), FixedToSingle(Waiting[1]));
    kPendingCurve:
      Path^.CubicTo(FixedToSingle(Waiting[0]), FixedToSingle(Waiting[1]), FixedToSingle(Waiting[2]),
        FixedToSingle(Waiting[3]), FixedToSingle(Waiting[4]), FixedToSingle(Waiting[5]));
  end;
  Pending := kNothing;
end;

{ a new contour }
procedure TCharstringRun.SinkMove(AX, AY: TFixed);
begin
  ToPixels(AX, AY);
  Pending := kPendingMove;
  Waiting[0] := AX;
  Waiting[1] := AY;
end;

procedure TCharstringRun.SinkLine(AX, AY: TFixed);
begin
  ToPixels(AX, AY);
  { a line of no length is left out }
  if Pending = kPendingCurve then
  begin
    if (Waiting[4] = AX) and (Waiting[5] = AY) then Exit;
  end
  else if (Pending <> kNothing) and (Waiting[0] = AX) and (Waiting[1] = AY) then Exit;
  Flush(False);
  Pending := kPendingLine;
  Waiting[0] := AX;
  Waiting[1] := AY;
end;

procedure TCharstringRun.SinkCurve(X1, Y1, X2, Y2, AX, AY: TFixed);
begin
  { the piece before is certain now }
  Flush(False);
  ToPixels(X1, Y1);
  ToPixels(X2, Y2);
  ToPixels(AX, AY);
  Pending := kPendingCurve;
  Waiting[0] := X1;
  Waiting[1] := Y1;
  Waiting[2] := X2;
  Waiting[3] := Y2;
  Waiting[4] := AX;
  Waiting[5] := AY;
end;

{ the end of a contour }
procedure TCharstringRun.SinkClose;
begin
  Flush(True);
  if IsPathOpen then Path^.Close;
  IsPathOpen := False;
end;

{ and how the program is run }

procedure TCharstringRun.ClearStack;
begin
  Stack.Count := 0;
  Next := 0;
end;

{ it stands before the arguments of the first operator. HarfBuzz and Skia take the width from another table }
procedure TCharstringRun.ReadWidth;
begin
  HasSeenWidth := True;
end;

{ some fonts draw before they have moved }
procedure TCharstringRun.EnsureOpen;
begin
  if IsOpen then Exit;
  SinkMove(0, 0);
  IsOpen := True;
end;

{ the end of the contour, and the begin of the next }
procedure TCharstringRun.MoveBy(DX, DY: TFixed);
begin
  Inc(X, DX);
  Inc(Y, DY);
  if IsOpen then SinkClose;
  IsOpen := True;
  SinkMove(X, Y);
  ClearStack;
end;

{ a line from where the pen is }
procedure TCharstringRun.LineBy(DX, DY: TFixed);
begin
  Inc(X, DX);
  Inc(Y, DY);
  EnsureOpen;
  SinkLine(X, Y);
end;

{ six modes make two curves, three make one. The arguments are the distances
  from point to point }
procedure TCharstringRun.Curves(const Modes: array of TPointMode);
var
  Mode: TPointMode;
  FirstX, FirstY, Delta: TFixed;
  Points: array[0..3] of TFixed;
  Count: LongInt;
begin
  FirstX := X;
  FirstY := Y;
  Count := 0;
  EnsureOpen;
  for Mode in Modes do
  begin
    Delta := Stack.FixedAt(Next);
    { one or two arguments are taken }
    Inc(Next);
    case Mode of
      kDxDy:
        begin
          Inc(X, Delta);
          Inc(Y, Stack.FixedAt(Next));
          Inc(Next);
        end;
      kDyDx:
        begin
          Inc(Y, Delta);
          Inc(X, Stack.FixedAt(Next));
          Inc(Next);
        end;
      kDx: Inc(X, Delta);
      kDy: Inc(Y, Delta);
      { back to the height of the beginning }
      kDxFirstY:
        begin
          Inc(X, Delta);
          Y := FirstY;
        end;
      { the larger distance is given, and the other one goes back to the
        beginning }
      kDLarger:
        if Abs(X - FirstX) > Abs(Y - FirstY) then
        begin
          Inc(X, Delta);
          Y := FirstY;
        end
        else begin
          Inc(Y, Delta);
          X := FirstX;
        end;
    end;
    { with the third point the curve is complete }
    if Count = 4 then
    begin
      SinkCurve(Points[0], Points[1], Points[2], Points[3], X, Y);
      Count := 0;
    end
    else begin
      Points[Count] := X;
      Points[Count + 1] := Y;
      Inc(Count, 2);
    end;
  end;
end;

{ the operators of the programs }
const
  kHStem = 1;
  kVStem = 3;
  kVMoveTo = 4;
  kRLineTo = 5;
  kHLineTo = 6;
  kVLineTo = 7;
  kRRCurveTo = 8;
  kCallSubr = 10;
  kReturn = 11;
  kEscape = 12;
  kHsbw = 13;
  kEndChar = 14;
  kVsIndex = 15;
  kBlendOp = 16;
  kHStemHm = 18;
  kHintMask = 19;
  kCntrMask = 20;
  kRMoveTo = 21;
  kHMoveTo = 22;
  kVStemHm = 23;
  kRCurveLine = 24;
  kRLineCurve = 25;
  kVVCurveTo = 26;
  kHHCurveTo = 27;
  kCallGsubr = 29;
  kVHCurveTo = 30;
  kHVCurveTo = 31;
  { those after kEscape }
  kExtended = 256;
  kDotSection = kExtended + 0;
  kSeac = kExtended + 6;
  kSbw = kExtended + 7;
  kDiv = kExtended + 12;
  kCallOtherSubr = kExtended + 16;
  kPop = kExtended + 17;
  kSetCurrentPoint = kExtended + 33;
  kHFlex = kExtended + 34;
  kFlex = kExtended + 35;
  kHFlex1 = kExtended + 36;
  kFlex1 = kExtended + 37;

{ those that begin or end level or upright, so that some of their arguments are left out }
procedure TCharstringRun.CurveSeries(Op: LongInt);
var Count: LongInt; IsLevel, IsLast: Boolean;
begin
  { pairs that are too many are left out }
  Count := Stack.Count and not 2;
  Next := Stack.Count - Count;
  IsLevel := Op = kHVCurveTo;
  { each round draws one curve }
  while Next < Count do
    case Op of
      kHHCurveTo:
        begin
          { the first curve may have one argument more, for the other
            direction }
          if Odd(Count - Next) then
          begin
            Inc(Y, Stack.FixedAt(Next));
            Inc(Next);
          end;
          Curves([kDx, kDxDy, kDx]);
        end;
      kVVCurveTo:
        begin
          if Odd(Count - Next) then
          begin
            Inc(X, Stack.FixedAt(Next));
            Inc(Next);
          end;
          Curves([kDy, kDxDy, kDy]);
        end;
    { the curves change between level and upright, and the last may have a fifth
      argument }
    else
      IsLast := Count - Next = 5;
      if IsLevel then
        if IsLast then Curves([kDx, kDxDy, kDyDx]) else Curves([kDx, kDxDy, kDy])
      else if IsLast then Curves([kDy, kDxDy, kDxDy])
      else Curves([kDy, kDxDy, kDx]);
      IsLevel := not IsLevel;
    end;
  ClearStack;
end;

{ only their number matters here: so many bits has a mask }
procedure TCharstringRun.ReadStems;
begin
  { one number more than pairs: it is the width }
  if Odd(Stack.Count) and not HasSeenWidth then ReadWidth;
  HasSeenWidth := True;
  Inc(StemCount, Stack.Count div 2);
end;

{ a letter and an accent }
procedure TCharstringRun.Accent(Depth: LongInt);
var
  Glyph: LongWord;
  Letter, Mark: TFontData;
  BaseX, BaseY, DX, DY: TFixed;
  LetterCode, MarkCode: LongInt;
  HadWidth: Boolean;
begin
  { an accented letter cannot be put together of others of its kind }
  if IsInAccent then
  begin
    Stack.HasFailed := True;
    Exit;
  end;
  IsInAccent := True;
  { the letters in the standard encoding }
  MarkCode := Stack.PopInteger;
  LetterCode := Stack.PopInteger;
  if Stack.HasFailed or not Owner.GlyphOfCode(MarkCode, Glyph) or not Owner.FCharstrings.Get(Glyph, Mark) or
    not Owner.GlyphOfCode(LetterCode, Glyph) or not Owner.FCharstrings.Get(Glyph, Letter) then
  begin
    Stack.HasFailed := True;
    Exit;
  end;
  { where the accent stands }
  DY := Stack.PopFixed;
  DX := Stack.PopFixed;
  HadWidth := HasSeenWidth;
  BaseX := X;
  BaseY := Y;
  ClearStack;
  HasSeenWidth := False;
  { the accent is drawn first, as if it were a glyph }
  StemCount := 0;
  X := DX;
  Y := DY;
  Run(Mark, Depth + 1);
  if Stack.HasFailed then Exit;
  { and then the letter, where it would be without an accent }
  ClearStack;
  HasSeenWidth := False;
  StemCount := 0;
  X := BaseX;
  Y := BaseY;
  Run(Letter, Depth + 1);
  HasSeenWidth := HadWidth;
  IsInAccent := False;
end;

procedure TCharstringRun.EndGlyph(Depth: LongInt);
var HasAccent: Boolean;
begin
  { four numbers before the end are an old way to write an accented letter }
  HasAccent := Stack.Count > 1;
  if ((Stack.Count = 1) or (Stack.Count = 5)) and not HasSeenWidth then ReadWidth;
  HasSeenWidth := True;
  if HasAccent then Accent(Depth);
end;

{ runs a subroutine }
procedure TCharstringRun.Call(const Index: TCffIndex; Depth: LongInt);
var Code: TFontData;
begin
  if not Index.Get(LongWord(Stack.PopInteger + Index.Bias), Code) then Stack.HasFailed := True;
  if not Stack.HasFailed then Run(Code, Depth + 1);
end;

function TCharstringRun.Execute(Op: LongInt; const Code: TFontData; var Position: SizeInt; Depth: LongInt): Boolean;
var I, Size: LongInt; DX, DY: TFixed; IsLevel: Boolean;
begin
  Result := True;
  { what each operator does }
  case Op of
    { two curves, or one line if that is nearly the same. FreeType always draws the curves }
    kFlex:
      begin
        Curves([kDxDy, kDxDy, kDxDy, kDxDy, kDxDy, kDxDy]);
        ClearStack;
      end;
    { level at both ends, with six numbers left out }
    kHFlex:
      begin
        Curves([kDx, kDxDy, kDx, kDx, kDxFirstY, kDx]);
        ClearStack;
      end;
    kHFlex1:
      begin
        Curves([kDxDy, kDxDy, kDx, kDx, kDxDy, kDxFirstY]);
        ClearStack;
      end;
    { the last argument is for the larger distance }
    kFlex1:
      begin
        Curves([kDxDy, kDxDy, kDxDy, kDxDy, kDxDy, kDLarger]);
        ClearStack;
      end;
    kVsIndex:
      if not Blend.IsThere or not Blend.SetIndex(Word(Stack.PopInteger)) then Stack.HasFailed := True;
    kBlendOp:
      if Blend.IsThere then Stack.ApplyBlend(Blend) else Stack.HasFailed := True;
    { back to the program that called }
    kReturn: Result := False;
    kEndChar:
      begin
        EndGlyph(Depth);
        Result := False;
      end;
    { hints: they are only counted }
    kHStem, kVStem, kHStemHm, kVStemHm:
      begin
        ReadStems;
        ClearStack;
      end;
    { a mask that chooses hints: its bytes are skipped }
    kHintMask, kCntrMask:
      begin
        ReadStems;
        Size := (StemCount + 7) div 8;
        if not Code.Has(Position, Size) then Stack.HasFailed := True;
        Inc(Position, Size);
        ClearStack;
      end;
    { the pen moves. A number too many is the width }
    kRMoveTo:
      begin
        if (Stack.Count > 2) and not HasSeenWidth then ReadWidth;
        HasSeenWidth := True;
        DY := Stack.PopFixed;
        DX := Stack.PopFixed;
        MoveBy(DX, DY);
      end;
    kHMoveTo, kVMoveTo:
      begin
        if (Stack.Count > 1) and not HasSeenWidth then ReadWidth;
        HasSeenWidth := True;
        if Op = kHMoveTo then MoveBy(Stack.PopFixed, 0) else MoveBy(0, Stack.PopFixed);
      end;
    { lines, two arguments each }
    kRLineTo:
      begin
        I := 0;
        while I < Stack.Count do
        begin
          LineBy(Stack.ArgumentAt(I), Stack.ArgumentAt(I + 1));
          Inc(I, 2);
        end;
        ClearStack;
      end;
    { lines that are level and upright in turn }
    kHLineTo, kVLineTo:
      begin
        IsLevel := Op = kHLineTo;
        for I := 0 to Stack.Count - 1 do
        begin
          if IsLevel then LineBy(Stack.FixedAt(I), 0) else LineBy(0, Stack.FixedAt(I));
          IsLevel := not IsLevel;
        end;
        ClearStack;
      end;
    kHHCurveTo, kVVCurveTo, kHVCurveTo, kVHCurveTo: CurveSeries(Op);
    { curves, and perhaps a line at the end }
    kRRCurveTo, kRCurveLine:
      begin
        while Stack.Count - Next >= 6 do Curves([kDxDy, kDxDy, kDxDy]);
        if Op = kRCurveLine then LineBy(Stack.ArgumentAt(Next), Stack.ArgumentAt(Next + 1));
        ClearStack;
      end;
    { lines, and a curve at the end }
    kRLineCurve:
      begin
        while Stack.Count - Next > 6 do
        begin
          LineBy(Stack.ArgumentAt(Next), Stack.ArgumentAt(Next + 1));
          Inc(Next, 2);
        end;
        while Stack.Count - Next >= 6 do Curves([kDxDy, kDxDy, kDxDy]);
        ClearStack;
      end;
    kCallSubr: Call(Subroutines, Depth);
    kCallGsubr: Call(Owner.FGlobal, Depth);
    kDiv: Stack.Divide;
    { those of older fonts, that do nothing here }
    kHsbw, kSbw, kDotSection, kPop, kSetCurrentPoint: ;
    kSeac: Accent(Depth);
    { an old operator whose arguments are only taken away }
    kCallOtherSubr:
      begin
        Stack.PopInteger;
        I := Stack.PopInteger;
        if (I < 0) or (I > Stack.Count) then Stack.Count := 0 else Dec(Stack.Count, I);
      end;
  else
    ClearStack;
  end;
end;

function TCharstringRun.Run(const Code: TFontData; Depth: LongInt): Boolean;
var Position: SizeInt; Op, Number: LongInt;
begin
  Result := False;
  { a subroutine that calls itself does not end }
  if Depth > kNestingLimit then Stack.HasFailed := True;
  Position := 0;
  { each byte begins a number, or is an operator }
  while not Stack.HasFailed and Code.Has(Position, 1) do
  begin
    Op := Code.U8(Position);
    Inc(Position);
    if (Op = 28) or (Op >= 32) then
    begin
      { a whole number }
      if Op < 255 then
      begin
        if not ReadInteger(Code, Op, Position, Number) then Stack.HasFailed := True;
        Stack.Push(Number, False);
        Continue;
      end;
      { a number with 16 bits after the point }
      if not Code.Has(Position, 4) then Stack.HasFailed := True;
      Stack.Push(Code.I32(Position), True);
      Inc(Position, 4);
      Continue;
    end;
    if Op = kEscape then
    begin
      { the last byte of a program: no operator }
      if Code.Has(Position, 1) then Op := kExtended + Code.U8(Position);
      Inc(Position);
    end;
    if Op = kEndChar then Result := True;
    { the program ends, or returns }
    if not Execute(Op, Code, Position, Depth) then Break;
  end;
end;

end.
