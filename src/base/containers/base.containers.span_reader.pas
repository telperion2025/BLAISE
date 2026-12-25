{ base.containers.span_reader - reads a span from its beginning, piece by
  piece, and says so if there is not enough left. Ported from
  base/containers/span_reader.h, Chromium 150.0.7871.323. Copyright 2024 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

  What is different here:

  - Each reads into a variable and returns whether it could. If not, the
    variable stays as it was, and so does the reader. The forms that return a
    std::optional are not here, nor those with a size known to the compiler.
  - Whole numbers in the order of the processor are not here: on all of ours
    that is the LittleEndian one. }
unit base.containers.span_reader;

{$mode delphi}{$H+}

interface

uses base.containers.span;

type
  TSpanReader<T> = object
  private
    FRest: TSpan<T>;
    FOriginalSize: SizeInt;
  public
    constructor Create(const Buf: TSpan<T>);
    { a look at the next N, without copying them }
    function Read(N: SizeInt; var Piece: TSpan<T>): Boolean;
    { copies as many as Dest has room for, or none }
    function ReadCopy(const Dest: TSpan<T>): Boolean;
    function Skip(N: SizeInt): Boolean;
    function Remaining: SizeInt; inline;
    function RemainingSpan: TSpan<T>; inline;
    { how many were read or skipped }
    function NumRead: SizeInt; inline;
  end;

  { reads numbers as well }
  TByteSpanReader = object(TSpanReader<Byte>)
  private
    function ReadNumber(Size: SizeInt; BigEndian: Boolean; out V: QWord): Boolean;
  public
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
    function ReadChar(var V: AnsiChar): Boolean;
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
  Result := SizeUInt(N) <= SizeUInt(FRest.Len);
  if Result then Piece := FRest.TakeFirst(N);
end;

function TSpanReader<T>.ReadCopy(const Dest: TSpan<T>): Boolean;
begin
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
    for I := 0 to Size - 1 do V := V shl 8 or Bytes[I]
  else
    for I := Size - 1 downto 0 do V := V shl 8 or Bytes[I];
end;

{$push}{$R-}{ a signed number is the same bits }
{$macro on}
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
