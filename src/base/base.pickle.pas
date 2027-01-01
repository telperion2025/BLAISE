{ base.pickle - values one behind the other in memory, to be sent to another
  process or written to a file. Ported from base/pickle.h and .cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

    P := TPickle.Create;
    P.WriteInt(5);
    P.WriteString(SV('five'));
    ...
    Iter := TPickleIterator.Create(P);
    if Iter.ReadInt(I) and Iter.ReadString(S) then ...

  Nothing says what kind of value there is: it must be read as it was written.
  Each begins at a multiple of 4. In front there is a header, which begins with
  how many bytes there are behind it; whoever sends one may want more in it.
  What comes from elsewhere may be anything, and all that reads takes that
  into account: after the first thing that is not there, there is nothing.

  What is different here:
  - A copy is made by CreateCopy and Assign, as TPickle is a class. The
    iterator is a record. None of them may outlive the pickle it reads.
  - ReadLong and WriteLong are for C's long, which has 32 bits on Windows; it
    is sent as 64 everywhere. }
unit base.pickle;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view, base.containers.span, base.memory.scoped_refptr;

type
  { as wide as a long is in C on this system }
  TCLong = {$ifdef WINDOWS}LongInt{$else}Int64{$endif};

  TPickle = class;

  TPickleIterator = record
  private
    { what has not been read yet }
    FRest: TByteSpan;
    { for an error: nothing can be read after it }
    procedure SkipToEnd;
    { a value of a fixed size, and what fills it up to a multiple of 4 }
    function ReadAligned(out Value; Size: SizeInt): Boolean;
    { a look at so many bytes, without copying them }
    function ReadBytesAndAlign(Count: SizeInt; out Bytes: TByteSpan): Boolean;
  public
    { an iterator that nobody has given a pickle has nothing to read }
    class operator Initialize(var A: TPickleIterator);
    { at the first value of this one }
    constructor Create(const Pickle: TPickle);
    { a pickle, header and all, that is not in one. There is nothing to read
      if it is not right }
    class function WithData(const Data: TByteSpan): TPickleIterator; static;
    { they return False, and leave the value as it was, if it is not there }
    function ReadBool(var Value: Boolean): Boolean;
    function ReadInt(var Value: LongInt): Boolean;
    function ReadLong(var Value: TCLong): Boolean;
    function ReadUInt16(var Value: Word): Boolean;
    function ReadUInt32(var Value: LongWord): Boolean;
    function ReadInt64(var Value: Int64): Boolean;
    function ReadUInt64(var Value: QWord): Boolean;
    function ReadFloat(var Value: Single): Boolean;
    function ReadDouble(var Value: Double): Boolean;
    function ReadString(var Value: RawByteString): Boolean;
    function ReadString16(var Value: UnicodeString): Boolean;
    { a view into the pickle: only for as long as that is there }
    function ReadStringPiece(var Value: TStringView): Boolean;
    function ReadData(var Value: TByteSpan): Boolean;
    { for so many bytes that WriteBytes has written }
    function ReadBytes(Count: SizeInt; out Value: TByteSpan): Boolean;
    { a number that says how many bytes follow; not below 0, but maybe more
      than there are }
    function ReadLength(var Value: SizeInt): Boolean;
    { goes past what WriteBytes has written }
    function SkipBytes(Count: SizeInt): Boolean;
    { also after an error }
    function ReachedEnd: Boolean;
    { with those that only fill up }
    function RemainingBytes: SizeInt;
  end;

  { what every pickle begins with. A header of somebody's own begins with this,
    and has its fields behind it }
  TPickleHeader = record
    { how many bytes there are behind the whole header }
    PayloadSize: LongWord;
  end;
  PPickleHeader = ^TPickleHeader;

  { something that goes with a pickle but is not bytes, like an open file }
  TPickleAttachment = class(TRefCounted)
  end;

  TPickle = class
  private
    { the header, and in the same piece of memory the values behind it }
    FHeader: PPickleHeader;
    { which is 0 if the header is not right }
    FHeaderSize: SizeInt;
    { without the header; kCapacityReadOnly for what belongs to somebody else }
    FCapacityAfterHeader: SizeInt;
    { where, behind the header, the next value goes }
    FWriteOffset: SizeInt;
    { makes room at the end as ClaimBytes does, but what is in it is by chance }
    function ClaimUninitializedBytes(Count: SizeInt): Pointer;
  protected
    { makes the memory larger or smaller. The capacity is without the header }
    procedure Resize(NewCapacity: SizeInt);
    { makes room for Count bytes, which are 0, at the end }
    function ClaimBytes(Count: SizeInt): Pointer;
  public const
    { it grows by a multiple of this }
    kPayloadUnit = 64;
  public
    constructor Create; overload;
    { with room for more in the header, which has a TPickleHeader at its
      beginning. At most kPayloadUnit }
    constructor Create(HeaderSize: SizeInt); overload;
    { a copy of a pickle in memory; it has no size if that is not right }
    constructor CreateWithData(const Data: TByteSpan);
    { the same without a copy: only to be read }
    constructor CreateWithUnownedBuffer(const Data: TByteSpan);
    constructor CreateCopy(Other: TPickle);
    destructor Destroy; override;
    { becomes a copy of Other, whatever it had before }
    procedure Assign(Other: TPickle);
    { header and all }
    function Size: SizeInt;
    { is there nothing at all, not even a header? A new pickle has one }
    function Empty: Boolean;
    { all of it, as it is sent }
    function AsBytes: TByteSpan;
    function AsWritableBytes: TByteSpan;
    function AsStringView: TStringView;
    { 0 for memory that is somebody else's }
    function GetTotalAllocatedSize: SizeInt;
    { the address of the header, for those that have more in it }
    function Header: Pointer;
    function HeaderSize: SizeInt;
    { -1 for a pickle that can only be read }
    function CapacityAfterHeader: SizeInt;
    { the bytes of the values, without the header }
    function PayloadSize: SizeInt;
    { where they are }
    function PayloadBytes: TByteSpan;

    procedure WriteBool(Value: Boolean);
    procedure WriteInt(Value: LongInt);
    procedure WriteLong(Value: TCLong);
    procedure WriteUInt16(Value: Word);
    procedure WriteUInt32(Value: LongWord);
    procedure WriteInt64(Value: Int64);
    procedure WriteUInt64(Value: QWord);
    procedure WriteFloat(Value: Single);
    procedure WriteDouble(Value: Double);
    procedure WriteString(const Value: TStringView);
    procedure WriteString16(const Value: TStringView16);
    { with how many there are in front }
    procedure WriteData(const Data: TByteSpan);
    { without it: whoever reads them must know }
    procedure WriteBytes(const Data: TByteSpan);
    { room for so many more, so that it need not grow often }
    procedure Reserve(Additional: SizeInt);

    { a pickle that can carry attachments does something else here }
    function WriteAttachment(Attachment: TPickleAttachment): Boolean; virtual;
    function ReadAttachment(var Iter: TPickleIterator; var Attachment: scoped_refptr<TPickleAttachment>): Boolean; virtual;
    function HasAttachments: Boolean; virtual;

    { How long the pickle is that Data begins with, of which there may not
      yet be everything. False if there is not even all of the header }
    class function PeekNext(HeaderSize: SizeInt; const Data: TByteSpan; out PickleSize: SizeInt): Boolean; static;
  end;

implementation

const
  { stands in FCapacityAfterHeader for a pickle that must not be changed }
  kCapacityReadOnly = -1;

{ To the next multiple of To_, which must be a power of two }
function AlignUp(Size, To_: SizeInt): SizeInt; inline;
begin
  Result := (Size + To_ - 1) and not (To_ - 1);
end;

{ ---- reading ---- }

class operator TPickleIterator.Initialize(var A: TPickleIterator);
begin
  A.FRest.Data := nil;
  A.FRest.Len := 0;
end;

constructor TPickleIterator.Create(const Pickle: TPickle);
begin
  FRest := Pickle.PayloadBytes;
end;

class function TPickleIterator.WithData(const Data: TByteSpan): TPickleIterator;
var
  Header: TPickleHeader;
  HeaderSize: SizeInt;
begin
  Result.FRest := ByteSpan(nil, 0);
  { there is not even the smallest header }
  if Data.Len < SizeOf(Header) then Exit;
  { copied, as Data may begin at an address where a LongWord should not be
    read }
  Move(Data.Data^, Header, SizeOf(Header));
  { it says that there is more than has come. Compared like this nothing can
    overflow }
  if Header.PayloadSize > Data.Len - SizeOf(Header) then Exit;
  { the payload is at the end, so what is before it is the header, however long
    the sender's is }
  HeaderSize := Data.Len - Header.PayloadSize;
  { values begin at multiples of 4, so a header must end at one }
  if HeaderSize <> AlignUp(HeaderSize, 4) then Exit;
  Result.FRest := Data.Subspan(HeaderSize);
end;

procedure TPickleIterator.SkipToEnd;
begin
  { of length 0, but still pointing into the pickle }
  FRest := FRest.Last(0);
end;

function TPickleIterator.ReadBytesAndAlign(Count: SizeInt; out Bytes: TByteSpan): Boolean;
var Skip: SizeInt;
begin
  { Count may come from the pickle itself, so it can be anything }
  if (Count < 0) or (Count > FRest.Len) then
  begin
    SkipToEnd;
    Exit(False);
  end;
  Bytes := FRest.TakeFirst(Count);
  { the last value may lack its filling, which is no error }
  Skip := AlignUp(Count, 4) - Count;
  if Skip > FRest.Len then Skip := FRest.Len;
  FRest.TakeFirst(Skip);
  Result := True;
end;

function TPickleIterator.ReadAligned(out Value; Size: SizeInt): Boolean;
var Bytes: TByteSpan;
begin
  Result := ReadBytesAndAlign(Size, Bytes);
  if Result then Move(Bytes.Data^, Value, Size);
end;

function TPickleIterator.ReadBool(var Value: Boolean): Boolean;
var B: Byte;
begin
  { it was written as four bytes, of which the first says it }
  Result := ReadAligned(B, 1);
  if Result then Value := B <> 0;
end;

function TPickleIterator.ReadInt(var Value: LongInt): Boolean;
begin
  Result := ReadAligned(Value, 4);
end;

{ always 64 bits in the pickle, so that both sides agree whatever their long
  is }
function TPickleIterator.ReadLong(var Value: TCLong): Boolean;
var V: Int64;
begin
  if not ReadInt64(V) then Exit(False);
  {$ifdef WINDOWS}
  { the other side may have a long of 64 bits, with a number that is too large
    for ours }
  if (V < Low(TCLong)) or (V > High(TCLong)) then
  begin
    SkipToEnd;
    Exit(False);
  end;
  {$endif}
  Value := V;
  Result := True;
end;

function TPickleIterator.ReadUInt16(var Value: Word): Boolean;
begin
  Result := ReadAligned(Value, 2);
end;

function TPickleIterator.ReadUInt32(var Value: LongWord): Boolean;
begin
  Result := ReadAligned(Value, 4);
end;

function TPickleIterator.ReadInt64(var Value: Int64): Boolean;
begin
  Result := ReadAligned(Value, 8);
end;

function TPickleIterator.ReadUInt64(var Value: QWord): Boolean;
begin
  Result := ReadAligned(Value, 8);
end;

function TPickleIterator.ReadFloat(var Value: Single): Boolean;
begin
  Result := ReadAligned(Value, 4);
end;

function TPickleIterator.ReadDouble(var Value: Double): Boolean;
begin
  Result := ReadAligned(Value, 8);
end;

function TPickleIterator.ReadLength(var Value: SizeInt): Boolean;
var V: LongInt;
begin
  if not ReadInt(V) then Exit(False);
  { as nobody can have written that, the pickle is broken }
  if V < 0 then
  begin
    SkipToEnd;
    Exit(False);
  end;
  Value := V;
  Result := True;
end;

function TPickleIterator.ReadData(var Value: TByteSpan): Boolean;
var
  Len: SizeInt;
  Bytes: TByteSpan;
begin
  Result := ReadLength(Len) and ReadBytesAndAlign(Len, Bytes);
  if Result then Value := Bytes;
end;

function TPickleIterator.ReadStringPiece(var Value: TStringView): Boolean;
var Bytes: TByteSpan;
begin
  Result := ReadData(Bytes);
  { AsStringView copies nothing: Value points into the pickle }
  if Result then Value := AsStringView(Bytes);
end;

function TPickleIterator.ReadString(var Value: RawByteString): Boolean;
var V: TStringView;
begin
  Result := ReadStringPiece(V);
  { here the characters are copied, so the string may outlive the pickle }
  if Result then Value := V.ToString;
end;

function TPickleIterator.ReadString16(var Value: UnicodeString): Boolean;
var
  Len: SizeInt;
  Bytes: TByteSpan;
begin
  { a length has 31 bits, so twice that is still a SizeInt with 64 }
  if not ReadLength(Len) then Exit(False);
  if Len > High(SizeInt) div 2 then
  begin
    SkipToEnd;
    Exit(False);
  end;
  { the length counts characters, of two bytes each }
  if not ReadBytesAndAlign(Len * 2, Bytes) then Exit(False);
  SetLength(Value, Len);
  if Len > 0 then Move(Bytes.Data^, Pointer(Value)^, Bytes.Len);
  Result := True;
end;

function TPickleIterator.ReadBytes(Count: SizeInt; out Value: TByteSpan): Boolean;
begin
  Result := ReadBytesAndAlign(Count, Value);
end;

function TPickleIterator.SkipBytes(Count: SizeInt): Boolean;
var Bytes: TByteSpan;
begin
  Result := ReadBytesAndAlign(Count, Bytes);
end;

function TPickleIterator.ReachedEnd: Boolean;
begin
  Result := FRest.Len = 0;
end;

function TPickleIterator.RemainingBytes: SizeInt;
begin
  Result := FRest.Len;
end;

{ ---- the pickle ---- }

constructor TPickle.Create;
begin
  Create(SizeOf(TPickleHeader));
end;

constructor TPickle.Create(HeaderSize: SizeInt);
begin
  Assert((HeaderSize >= SizeOf(TPickleHeader)) and (HeaderSize <= kPayloadUnit));
  { the first value has to begin at a multiple of 4 }
  FHeaderSize := AlignUp(HeaderSize, 4);
  Resize(kPayloadUnit);
  FHeader^.PayloadSize := 0;
end;

constructor TPickle.CreateWithUnownedBuffer(const Data: TByteSpan);
begin
  FHeader := Pointer(Data.Data);
  FCapacityAfterHeader := kCapacityReadOnly;
  { the payload is what the header says; all before it is the header. Without a
    whole TPickleHeader the size stays 0 }
  if Data.Len >= SizeOf(TPickleHeader) then FHeaderSize := Data.Len - SizeInt(FHeader^.PayloadSize);
  { a header that says there is more than there is, or that does not end where
    a value could begin }
  if (FHeaderSize < 0) or (FHeaderSize <> AlignUp(FHeaderSize, 4)) then FHeaderSize := 0;
  { so all other methods see at once that there is nothing }
  if FHeaderSize = 0 then FHeader := nil;
end;

constructor TPickle.CreateWithData(const Data: TByteSpan);
var Unowned: TPickle;
begin
  Unowned := TPickle.CreateWithUnownedBuffer(Data);
  { look at it where it is, which also checks it, and then copy it }
  try
    CreateCopy(Unowned);
  finally
    Unowned.Free;
  end;
  CHECK(FCapacityAfterHeader <> kCapacityReadOnly);
end;

constructor TPickle.CreateCopy(Other: TPickle);
begin
  FHeaderSize := Other.FHeaderSize;
  FWriteOffset := Other.FWriteOffset;
  if Other.FHeader <> nil then
  begin
    Resize(Other.FHeader^.PayloadSize);
    Move(Other.FHeader^, FHeader^, Other.Size);
  end;
end;

destructor TPickle.Destroy;
begin
  { memory that belongs to somebody else is not freed here }
  if FCapacityAfterHeader <> kCapacityReadOnly then FreeMem(FHeader);
  inherited;
end;

procedure TPickle.Assign(Other: TPickle);
begin
  if Other = Self then Exit;
  { let go of the memory of somebody else, and begin with none }
  if FCapacityAfterHeader = kCapacityReadOnly then
  begin
    FHeader := nil;
    FCapacityAfterHeader := 0;
  end;
  { the values would be at another place, so begin again with new memory }
  if FHeaderSize <> Other.FHeaderSize then
  begin
    FreeMem(FHeader);
    FHeader := nil;
    FHeaderSize := Other.FHeaderSize;
  end;
  if Other.FHeader <> nil then
  begin
    Resize(Other.FHeader^.PayloadSize);
    Move(Other.FHeader^, FHeader^, Other.Size);
    FWriteOffset := Other.FWriteOffset;
  end;
end;

function TPickle.Size: SizeInt;
begin
  { Size is that of what is in use, not of the memory }
  if FHeader = nil then Result := 0 else Result := FHeaderSize + SizeInt(FHeader^.PayloadSize);
end;

function TPickle.Empty: Boolean;
begin
  Result := Size = 0;
end;

function TPickle.AsBytes: TByteSpan;
begin
  Result := ByteSpan(FHeader, Size);
end;

function TPickle.AsWritableBytes: TByteSpan;
begin
  CHECK((FHeader <> nil) and (FCapacityAfterHeader <> kCapacityReadOnly));
  Result := ByteSpan(FHeader, Size);
end;

function TPickle.AsStringView: TStringView;
begin
  Result := base.containers.span.AsStringView(AsBytes);
end;

function TPickle.GetTotalAllocatedSize: SizeInt;
begin
  { the memory of somebody else does not count }
  if FCapacityAfterHeader = kCapacityReadOnly then Result := 0 else Result := FHeaderSize + FCapacityAfterHeader;
end;

function TPickle.Header: Pointer;
begin
  Result := FHeader;
end;

function TPickle.HeaderSize: SizeInt;
begin
  Result := FHeaderSize;
end;

function TPickle.CapacityAfterHeader: SizeInt;
begin
  Result := FCapacityAfterHeader;
end;

function TPickle.PayloadSize: SizeInt;
begin
  if FHeader = nil then Result := 0 else Result := FHeader^.PayloadSize;
end;

function TPickle.PayloadBytes: TByteSpan;
begin
  { without the header, which AsBytes has }
  if FHeader = nil then Result := ByteSpan(nil, 0) else Result := AsBytes.Subspan(FHeaderSize);
end;

{ ---- writing ---- }

procedure TPickle.Resize(NewCapacity: SizeInt);
begin
  CHECK(FCapacityAfterHeader <> kCapacityReadOnly);
  { always a multiple of kPayloadUnit, so that small values do not each need new
    memory }
  FCapacityAfterHeader := AlignUp(NewCapacity, kPayloadUnit);
  ReallocMem(FHeader, GetTotalAllocatedSize);
  CHECK(FHeader <> nil);
end;

function TPickle.ClaimUninitializedBytes(Count: SizeInt): Pointer;
const
  kPickleHeapAlign = 4096;
var
  DataLen, NewSize, NewCapacity: SizeInt;
begin
  CHECK(FCapacityAfterHeader <> kCapacityReadOnly);
  { what the value takes with its filling }
  DataLen := AlignUp(Count, 4);
  { the header has 32 bits for the size, so more than that cannot be sent }
  CHECK((Count >= 0) and (DataLen <= SizeInt(High(LongWord)) - FWriteOffset));
  NewSize := FWriteOffset + DataLen;
  if NewSize > FCapacityAfterHeader then
  begin
    { twice as much; when that is a lot, a little less than whole pages }
    NewCapacity := FCapacityAfterHeader * 2;
    if NewCapacity > kPickleHeapAlign then NewCapacity := AlignUp(NewCapacity, kPickleHeapAlign) - kPayloadUnit;
    if NewCapacity < NewSize then NewCapacity := NewSize;
    Resize(NewCapacity);
  end;
  Result := PByte(FHeader) + FHeaderSize + FWriteOffset;
  { the filling is 0, so that nothing that was in memory before is sent with
    it }
  FillChar((PByte(Result) + Count)^, DataLen - Count, 0);
  FHeader^.PayloadSize := NewSize;
  FWriteOffset := NewSize;
end;

function TPickle.ClaimBytes(Count: SizeInt): Pointer;
begin
  Result := ClaimUninitializedBytes(Count);
  FillChar(Result^, Count, 0);
end;

procedure TPickle.Reserve(Additional: SizeInt);
var DataLen, NewSize: SizeInt;
begin
  DataLen := AlignUp(Additional, 4);
  CHECK((Additional >= 0) and (DataLen <= SizeInt(High(LongWord)) - FWriteOffset));
  NewSize := FWriteOffset + DataLen;
  if NewSize > FCapacityAfterHeader then Resize(FCapacityAfterHeader * 2 + NewSize);
end;

procedure TPickle.WriteBytes(const Data: TByteSpan);
var P: Pointer;
begin
  P := ClaimUninitializedBytes(Data.Len);
  if Data.Len > 0 then Move(Data.Data^, P^, Data.Len);
end;

procedure TPickle.WriteBool(Value: Boolean);
begin
  { a Boolean takes four bytes like a whole number }
  WriteInt(Ord(Value));
end;

procedure TPickle.WriteInt(Value: LongInt);
begin
  WriteBytes(ByteSpan(@Value, 4));
end;

procedure TPickle.WriteLong(Value: TCLong);
begin
  WriteInt64(Value);
end;

procedure TPickle.WriteUInt16(Value: Word);
begin
  WriteBytes(ByteSpan(@Value, 2));
end;

procedure TPickle.WriteUInt32(Value: LongWord);
begin
  WriteBytes(ByteSpan(@Value, 4));
end;

procedure TPickle.WriteInt64(Value: Int64);
begin
  WriteBytes(ByteSpan(@Value, 8));
end;

procedure TPickle.WriteUInt64(Value: QWord);
begin
  WriteBytes(ByteSpan(@Value, 8));
end;

procedure TPickle.WriteFloat(Value: Single);
begin
  WriteBytes(ByteSpan(@Value, 4));
end;

procedure TPickle.WriteDouble(Value: Double);
begin
  WriteBytes(ByteSpan(@Value, 8));
end;

procedure TPickle.WriteData(const Data: TByteSpan);
begin
  { the length is written as a LongInt }
  CHECK(Data.Len <= High(LongInt));
  WriteInt(Data.Len);
  WriteBytes(Data);
end;

procedure TPickle.WriteString(const Value: TStringView);
begin
  WriteData(AsByteSpan(Value));
end;

procedure TPickle.WriteString16(const Value: TStringView16);
begin
  CHECK(Value.Len <= High(LongInt));
  { how many characters, not bytes; ReadString16 expects the same }
  WriteInt(Value.Len);
  WriteBytes(AsByteSpan(Value));
end;

{ A plain pickle holds only bytes. These three are for its heirs }
function TPickle.WriteAttachment(Attachment: TPickleAttachment): Boolean;
begin
  Result := False;
end;

function TPickle.ReadAttachment(var Iter: TPickleIterator; var Attachment: scoped_refptr<TPickleAttachment>): Boolean;
begin
  Result := False;
end;

function TPickle.HasAttachments: Boolean;
begin
  Result := False;
end;

class function TPickle.PeekNext(HeaderSize: SizeInt; const Data: TByteSpan; out PickleSize: SizeInt): Boolean;
var Payload: LongWord;
begin
  { the size of the header has to be one that Create accepts }
  Assert((HeaderSize = AlignUp(HeaderSize, 4)) and (HeaderSize >= SizeOf(TPickleHeader)) and
    (HeaderSize <= kPayloadUnit));
  { not enough has come to know anything }
  if Data.Len < HeaderSize then Exit(False);
  Move(Data.Data^, Payload, SizeOf(Payload));
  {$ifdef CPU32}
  { with 32 bits the sum could overflow. The largest number says that it will
    never be complete }
  if Payload > LongWord(High(SizeInt) - HeaderSize) then
  begin
    PickleSize := High(SizeInt);
    Exit(True);
  end;
  {$endif}
  PickleSize := HeaderSize + SizeInt(Payload);
  Result := True;
end;

end.
