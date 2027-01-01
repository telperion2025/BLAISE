{ skrifa.font_data - reads the numbers in a font file, which stand there with the
  high byte first. After read-fonts 0.39.2's src/font_data.rs and font-types
  0.11.3's src/fixed.rs, which Chromium 150 has. Copyright 2022-2025 the
  Fontations project. Pascal version copyright (c) 2026 Andrew Christison. MIT
  licence, see licences/fontations.txt.

  What is different here:
  - What lies outside of the data reads as 0. Where it matters, Has tells. }
unit skrifa.font_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$excessprecision off}{$Q-}{$R-}

interface

type
  { part of a font file. It does not own the bytes }
  TFontData = record
    Data: PByte;
    Size: SizeInt;
    class function Create(AData: PByte; ASize: SizeInt): TFontData; static; inline;
    function Has(Offset, Count: SizeInt): Boolean; inline;
    function U8(Offset: SizeInt): Byte; inline;
    function I8(Offset: SizeInt): ShortInt; inline;
    function U16(Offset: SizeInt): Word; inline;
    function I16(Offset: SizeInt): SmallInt; inline;
    function U24(Offset: SizeInt): LongWord; inline;
    function U32(Offset: SizeInt): LongWord; inline;
    function I32(Offset: SizeInt): LongInt; inline;
    { all from Offset on; empty if that is outside }
    function From(Offset: SizeInt): TFontData; inline;
    { empty if some of it is outside }
    function Slice(Offset, Count: SizeInt): TFontData; inline;
    { what an offset that stands at Offset leads to. Empty if it is 0 }
    function At16(Offset: SizeInt): TFontData; inline;
    function At32(Offset: SizeInt): TFontData; inline;
    function IsEmpty: Boolean; inline;
  end;

  { with 16 bits after the point, or 6 }
  TFixed = type LongInt;
  TF26Dot6 = type LongInt;

{ of two numbers of which the second has 16 bits after the point: the first one's kind }
function MulFixed(A, B: LongInt): LongInt; inline;
function DivFixed(A, B: LongInt): LongInt;
{ A * B / C, to the nearest }
function MulDiv(A, B, C: LongInt): LongInt;
function FixedToSingle(A: TFixed): Single; inline;
function F26Dot6ToSingle(A: TF26Dot6): Single; inline;
{ four letters }
function FontTag(const Name: AnsiString): LongWord;

implementation

class function TFontData.Create(AData: PByte; ASize: SizeInt): TFontData;
begin
  Result.Data := AData;
  Result.Size := ASize;
end;

function TFontData.Has(Offset, Count: SizeInt): Boolean;
begin
  { written so that not even huge numbers can overflow }
  Result := (Offset >= 0) and (Count >= 0) and (Count <= Size) and (Offset <= Size - Count);
end;

function TFontData.U8(Offset: SizeInt): Byte;
begin
  if Has(Offset, 1) then Result := Data[Offset] else Result := 0;
end;

function TFontData.I8(Offset: SizeInt): ShortInt;
begin
  Result := ShortInt(U8(Offset));
end;

function TFontData.U16(Offset: SizeInt): Word;
begin
  if Has(Offset, 2) then Result := Data[Offset] shl 8 or Data[Offset + 1] else Result := 0;
end;

function TFontData.I16(Offset: SizeInt): SmallInt;
begin
  Result := SmallInt(U16(Offset));
end;

function TFontData.U24(Offset: SizeInt): LongWord;
begin
  if Has(Offset, 3) then Result := LongWord(Data[Offset]) shl 16 or Data[Offset + 1] shl 8 or Data[Offset + 2]
  else Result := 0;
end;

function TFontData.U32(Offset: SizeInt): LongWord;
begin
  if Has(Offset, 4) then Result := LongWord(Data[Offset]) shl 24 or LongWord(Data[Offset + 1]) shl 16 or
    LongWord(Data[Offset + 2]) shl 8 or Data[Offset + 3]
  else Result := 0;
end;

function TFontData.I32(Offset: SizeInt): LongInt;
begin
  Result := LongInt(U32(Offset));
end;

function TFontData.From(Offset: SizeInt): TFontData;
begin
  if (Offset >= 0) and (Offset < Size) then Result := Create(Data + Offset, Size - Offset)
  else Result := Create(nil, 0);
end;

function TFontData.Slice(Offset, Count: SizeInt): TFontData;
begin
  if Has(Offset, Count) then Result := Create(Data + Offset, Count) else Result := Create(nil, 0);
end;

function TFontData.At16(Offset: SizeInt): TFontData;
var Target: SizeInt;
begin
  Target := U16(Offset);
  { 0 stands for no table at all }
  if Target = 0 then Result := Create(nil, 0) else Result := From(Target);
end;

function TFontData.At32(Offset: SizeInt): TFontData;
var Target: SizeInt;
begin
  Target := U32(Offset);
  if Target = 0 then Result := Create(nil, 0) else Result := From(Target);
end;

function TFontData.IsEmpty: Boolean;
begin
  Result := Size = 0;
end;

function MulFixed(A, B: LongInt): LongInt;
var Product: Int64;
begin
  Product := Int64(A) * B;
  { rounded to the nearest, and halves away from 0 }
  Result := LongInt(SarInt64(Product + $8000 - Ord(Product < 0), 16));
end;

function DivFixed(A, B: LongInt): LongInt;
var
  Quotient: LongWord;
  Divisor: QWord;
begin
  { the signs are kept apart, so that the division rounds the same way on both
    sides of 0 }
  Divisor := Abs(Int64(B));
  { to divide by 0 gives the largest number there is, as in FreeType }
  if Divisor = 0 then Quotient := $7FFFFFFF
  else Quotient := LongWord((QWord(Abs(Int64(A))) shl 16 + Divisor shr 1) div Divisor);
  { the sign: minus if only one of them has it }
  if (A < 0) xor (B < 0) then Result := LongInt(0 - Quotient) else Result := LongInt(Quotient);
end;

function MulDiv(A, B, C: LongInt): LongInt;
var
  Quotient: LongWord;
  Divisor: QWord;
begin
  Divisor := Abs(Int64(C));
  if Divisor = 0 then Quotient := $7FFFFFFF
  { in 64 bits the product cannot overflow }
  else Quotient := LongWord((QWord(Abs(Int64(A))) * QWord(Abs(Int64(B))) + Divisor shr 1) div Divisor);
  if (A < 0) xor (B < 0) xor (C < 0) then Result := LongInt(0 - Quotient) else Result := LongInt(Quotient);
end;

function FixedToSingle(A: TFixed): Single;
begin
  Result := Single(A) * Single(1 / 65536);
end;

function F26Dot6ToSingle(A: TF26Dot6): Single;
begin
  Result := Single(A) * Single(1 / 64);
end;

function FontTag(const Name: AnsiString): LongWord;
begin
  Assert(Length(Name) = 4);
  { the first letter is the highest byte, as in the file }
  Result := LongWord(Ord(Name[1])) shl 24 or LongWord(Ord(Name[2])) shl 16 or LongWord(Ord(Name[3])) shl 8 or
    Ord(Name[4]);
end;

end.
