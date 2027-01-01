{ base.containers.span_writer - fills a span from its beginning, piece by
  piece, and says so if there is not enough room left. Ported from
  base/containers/span_writer.h, Chromium 150.0.7871.323. Copyright 2024 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Every one of them writes all or nothing, and returns which. What is
  different here:

  - Skip gives the piece it skipped through a variable, not a std::optional.
  - Whole numbers in the order of the processor are not here: on all of ours
    that is the LittleEndian one. }
unit base.containers.span_writer;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.containers.span;

type
  { As in TSpanReader, FRest becomes shorter from the front }
  TSpanWriter<T> = object
  private
    { where nothing was written yet }
    FRest: TSpan<T>;
    FOriginalSize: SizeInt;
  public
    constructor Create(const Buf: TSpan<T>);
    { all of Data }
    function Write(const Data: TSpan<T>): Boolean; overload;
    { a single one }
    function Write(const Value: T): Boolean; overload;
    { leaves N as they are }
    function Skip(N: SizeInt): Boolean; overload;
    { Skipped is where they are, to be filled later }
    function Skip(N: SizeInt; var Skipped: TSpan<T>): Boolean; overload;
    { how many still fit }
    function Remaining: SizeInt; inline;
    { what has not been written }
    function RemainingSpan: TSpan<T>; inline;
    { how many were written or skipped }
    function NumWritten: SizeInt; inline;
  end;

  { writes numbers as well }
  TByteSpanWriter = object(TSpanWriter<Byte>)
  private
    { the lowest Size bytes of V; the highest of them first if BigEndian }
    function WriteNumber(V: QWord; Size: SizeInt; BigEndian: Boolean): Boolean;
  public
    { U is without a sign and I with one; the number behind it says how many
      bits }
    function WriteU8(V: Byte): Boolean;
    function WriteU16BigEndian(V: Word): Boolean;
    function WriteU32BigEndian(V: LongWord): Boolean;
    function WriteU64BigEndian(V: QWord): Boolean;
    function WriteU16LittleEndian(V: Word): Boolean;
    function WriteU32LittleEndian(V: LongWord): Boolean;
    function WriteU64LittleEndian(V: QWord): Boolean;
    function WriteI8(V: ShortInt): Boolean;
    function WriteI16BigEndian(V: SmallInt): Boolean;
    function WriteI32BigEndian(V: LongInt): Boolean;
    function WriteI64BigEndian(V: Int64): Boolean;
    function WriteI16LittleEndian(V: SmallInt): Boolean;
    function WriteI32LittleEndian(V: LongInt): Boolean;
    function WriteI64LittleEndian(V: Int64): Boolean;
  end;

implementation

constructor TSpanWriter<T>.Create(const Buf: TSpan<T>);
begin
  FRest := Buf;
  FOriginalSize := Buf.Len;
end;

function TSpanWriter<T>.Write(const Data: TSpan<T>): Boolean;
begin
  Result := Data.Len <= FRest.Len;
  { TakeFirst moves on, and gives the piece that is written to }
  if Result then FRest.TakeFirst(Data.Len).CopyFrom(Data);
end;

function TSpanWriter<T>.Write(const Value: T): Boolean;
begin
  Result := FRest.Len > 0;
  if not Result then Exit;
  FRest[0] := Value;
  FRest.TakeFirst(1);
end;

function TSpanWriter<T>.Skip(N: SizeInt): Boolean;
begin
  Result := SizeUInt(N) <= SizeUInt(FRest.Len);
  if Result then FRest.TakeFirst(N);
end;

function TSpanWriter<T>.Skip(N: SizeInt; var Skipped: TSpan<T>): Boolean;
begin
  Result := SizeUInt(N) <= SizeUInt(FRest.Len);
  if Result then Skipped := FRest.TakeFirst(N);
end;

function TSpanWriter<T>.Remaining: SizeInt;
begin
  Result := FRest.Len;
end;

function TSpanWriter<T>.RemainingSpan: TSpan<T>;
begin
  Result := FRest;
end;

function TSpanWriter<T>.NumWritten: SizeInt;
begin
  Result := FOriginalSize - FRest.Len;
end;

function TByteSpanWriter.WriteNumber(V: QWord; Size: SizeInt; BigEndian: Boolean): Boolean;
var Bytes: TByteSpan; I: SizeInt;
begin
  Bytes := Default(TByteSpan);
  Result := Skip(Size, Bytes);
  if not Result then Exit;
  for I := 0 to Size - 1 do
  begin
    { the lowest byte goes to the end or to the beginning; then the next one
      comes down }
    if BigEndian then Bytes[Size - 1 - I] := V and $FF else Bytes[I] := V and $FF;
    V := V shr 8;
  end;
end;

{$push}{$R-}{ a signed number is the same bits }
{$macro on}
{ all of these are the same but for the size and the order, which the compiler
  puts in for V and IS_BIG }
{$define WRITE_BODY := begin Result := WriteNumber(QWord(V), SizeOf(V), IS_BIG); end}
{$define IS_BIG := True}
function TByteSpanWriter.WriteU8(V: Byte): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteU16BigEndian(V: Word): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteU32BigEndian(V: LongWord): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteU64BigEndian(V: QWord): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI8(V: ShortInt): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI16BigEndian(V: SmallInt): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI32BigEndian(V: LongInt): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI64BigEndian(V: Int64): Boolean; WRITE_BODY;
{$define IS_BIG := False}
function TByteSpanWriter.WriteU16LittleEndian(V: Word): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteU32LittleEndian(V: LongWord): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteU64LittleEndian(V: QWord): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI16LittleEndian(V: SmallInt): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI32LittleEndian(V: LongInt): Boolean; WRITE_BODY;
function TByteSpanWriter.WriteI64LittleEndian(V: Int64): Boolean; WRITE_BODY;
{$pop}

end.
