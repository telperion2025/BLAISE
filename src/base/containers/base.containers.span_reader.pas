{ base.containers.span_reader - reads a span from its beginning, piece by
  piece, and says so if there is not enough left. Ported from
  base/containers/span_reader.h, Chromium 150.0.7871.323. Copyright 2024 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:

  - Each reads into a variable and returns whether it could. If not, the
    variable stays as it was, and so does the reader. The forms that return a
    std::optional are not here, nor those with a size known to the compiler.
  - Whole numbers in the order of the processor are not here: on all of ours
    that is the LittleEndian one. }
unit base.containers.span_reader;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.containers.span;

type
  { The position is not a number: FRest becomes shorter from the front with
    every read }
  TSpanReader<T> = object
  private
    { what has not been read }
    FRest: TSpan<T>;
    FOriginalSize: SizeInt;
  public
    constructor Create(const Buf: TSpan<T>);
    { a look at the next N, without copying them }
    function Read(N: SizeInt; var Piece: TSpan<T>): Boolean;
    { copies as many as Dest has room for, or none }
    function ReadCopy(const Dest: TSpan<T>): Boolean;
    { goes on by N without looking at them }
    function Skip(N: SizeInt): Boolean;
    { how many there still are }
    function Remaining: SizeInt; inline;
    { a look at them; they are not read by it }
    function RemainingSpan: TSpan<T>; inline;
    { how many were read or skipped }
    function NumRead: SizeInt; inline;
  end;

  { reads numbers as well }
  TByteSpanReader = object(TSpanReader<Byte>)
  private
    { Size bytes as a number without a sign: the first byte is the highest if
      BigEndian, or else the lowest }
    function ReadNumber(Size: SizeInt; BigEndian: Boolean; out V: QWord): Boolean;
  public
    { U is without a sign and I with one; the number behind it says how many
      bits }
    function ReadU8(var V: Byte): Boolean;
    function ReadU16BigEndian(var V: Word): Boolean;
    function ReadU32BigEndian(var V: LongWord): Boolean;
    function ReadU64BigEndian(var V: QWord): Boolean;
    function ReadU16LittleEndian(var V: Word): Boolean;
    function ReadU32LittleEndian(var V: LongWord): Boolean;
    function ReadU64LittleEndian(var V: QWord): Boolean;
    function ReadI8(var V: ShortInt): Boolean;
    function ReadI16BigEndian(var V: SmallInt): Boolean;
    function ReadI32BigEndian(var V: LongInt): Boolean;
    function ReadI64BigEndian(var V: Int64): Boolean;
    function ReadI16LittleEndian(var V: SmallInt): Boolean;
    function ReadI32LittleEndian(var V: LongInt): Boolean;
    function ReadI64LittleEndian(var V: Int64): Boolean;
    { one byte, as a character }
    function ReadChar(var V: AnsiChar): Boolean;
    { as they are in memory here }
    function ReadFloatNativeEndian(var V: Single): Boolean;
    function ReadDoubleNativeEndian(var V: Double): Boolean;
  end;

implementation

constructor TSpanReader<T>.Create(const Buf: TSpan<T>);
begin
  FRest := Buf;
  FOriginalSize := Buf.Len;
end;

function TSpanReader<T>.Read(N: SizeInt; var Piece: TSpan<T>): Boolean;
begin
  { without a sign, so that a negative N is too much }
  Result := SizeUInt(N) <= SizeUInt(FRest.Len);
  if Result then Piece := FRest.TakeFirst(N);
end;

function TSpanReader<T>.ReadCopy(const Dest: TSpan<T>): Boolean;
begin
  { it is checked first: TakeFirst would end the program }
  Result := Dest.Len <= FRest.Len;
  if Result then Dest.CopyFrom(FRest.TakeFirst(Dest.Len));
end;

function TSpanReader<T>.Skip(N: SizeInt): Boolean;
begin
  Result := SizeUInt(N) <= SizeUInt(FRest.Len);
  if Result then FRest.TakeFirst(N);
end;

function TSpanReader<T>.Remaining: SizeInt;
begin
  Result := FRest.Len;
end;

function TSpanReader<T>.RemainingSpan: TSpan<T>;
begin
  Result := FRest;
end;

function TSpanReader<T>.NumRead: SizeInt;
begin
  Result := FOriginalSize - FRest.Len;
end;

function TByteSpanReader.ReadNumber(Size: SizeInt; BigEndian: Boolean; out V: QWord): Boolean;
var Bytes: TByteSpan; I: SizeInt;
begin
  V := 0;
  Bytes := Default(TByteSpan);
  Result := Read(Size, Bytes);
  if not Result then Exit;
  if BigEndian then
    { whatever was read before moves up by eight bits. So the highest byte has
      to come first }
    for I := 0 to Size - 1 do V := V shl 8 or Bytes[I]
  else
    for I := Size - 1 downto 0 do V := V shl 8 or Bytes[I];
end;

{$push}{$R-}{ a signed number is the same bits }
{$macro on}
{ all of these are the same but for the size and the order, which the compiler
  puts in for V and IS_BIG }
{$define READ_BODY := var N: QWord; begin Result := ReadNumber(SizeOf(V), IS_BIG, N); if Result then V := N; end}
{$define IS_BIG := True}
function TByteSpanReader.ReadU8(var V: Byte): Boolean; READ_BODY;
function TByteSpanReader.ReadU16BigEndian(var V: Word): Boolean; READ_BODY;
function TByteSpanReader.ReadU32BigEndian(var V: LongWord): Boolean; READ_BODY;
function TByteSpanReader.ReadU64BigEndian(var V: QWord): Boolean; READ_BODY;
function TByteSpanReader.ReadI8(var V: ShortInt): Boolean; READ_BODY;
function TByteSpanReader.ReadI16BigEndian(var V: SmallInt): Boolean; READ_BODY;
function TByteSpanReader.ReadI32BigEndian(var V: LongInt): Boolean; READ_BODY;
function TByteSpanReader.ReadI64BigEndian(var V: Int64): Boolean; READ_BODY;
{$define IS_BIG := False}
function TByteSpanReader.ReadU16LittleEndian(var V: Word): Boolean; READ_BODY;
function TByteSpanReader.ReadU32LittleEndian(var V: LongWord): Boolean; READ_BODY;
function TByteSpanReader.ReadU64LittleEndian(var V: QWord): Boolean; READ_BODY;
function TByteSpanReader.ReadI16LittleEndian(var V: SmallInt): Boolean; READ_BODY;
function TByteSpanReader.ReadI32LittleEndian(var V: LongInt): Boolean; READ_BODY;
function TByteSpanReader.ReadI64LittleEndian(var V: Int64): Boolean; READ_BODY;
{$pop}

function TByteSpanReader.ReadChar(var V: AnsiChar): Boolean;
begin
  Result := ReadCopy(ByteSpan(@V, SizeOf(V)));
end;

function TByteSpanReader.ReadFloatNativeEndian(var V: Single): Boolean;
begin
  Result := ReadCopy(ByteSpan(@V, SizeOf(V)));
end;

function TByteSpanReader.ReadDoubleNativeEndian(var V: Double): Boolean;
begin
  Result := ReadCopy(ByteSpan(@V, SizeOf(V)));
end;

end.
