{ base.containers.span - what base/containers/span.h is used for: a look at a
  row of things that belong to somebody else. Written for this port; the
  original, Chromium 150.0.7871.323, does much of its work when it is
  compiled, with the kinds of C++'s containers and with sizes that are known.

  Reading or writing outside of it ends the program. A span is good for as
  long as what it looks at is there and is not made longer.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit base.containers.span;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses base.strings.string_view;

type
  { Where something is, and how many there are. It keeps nothing alive }
  TSpan<T> = record
  public type
    PT = ^T;
  private
    function GetItem(I: SizeInt): T; inline;
    procedure SetItem(I: SizeInt; const Value: T); inline;
  public
    { the first of them, which may be nil if Len is 0 }
    Data: PT;
    Len: SizeInt;
    constructor Create(AData: Pointer; ALen: SizeInt);
    { is there nothing in it? }
    function Empty: Boolean; inline;
    { in bytes, not in things of kind T }
    function SizeBytes: SizeInt; inline;
    { all of these end the program if there is not that much }
    function First(Count: SizeInt): TSpan<T>; inline;
    function Last(Count: SizeInt): TSpan<T>; inline;
    { from Start on; all that remain, if Count is not given }
    function Subspan(Start: SizeInt; Count: SizeInt = npos): TSpan<T>; inline;
    { cuts the first ones off, and returns them }
    function TakeFirst(Count: SizeInt): TSpan<T>; inline;
    { both must be as long; they may overlap }
    procedure CopyFrom(const Other: TSpan<T>);
    { into the beginning of this one }
    procedure CopyPrefixFrom(const Other: TSpan<T>);
    { with a check each time }
    property Items[I: SizeInt]: T read GetItem write SetItem; default;
  end;

  { bytes are what most functions take }
  TByteSpan = TSpan<Byte>;
  TByteArray = array of Byte;

{ for memory of which only the address and the size are known }
function ByteSpan(Data: Pointer; Len: SizeInt): TByteSpan; inline;
{ the bytes of a text, which is not made one's own first: only to be read }
function AsByteSpan(const S: RawByteString): TByteSpan; overload; inline;
function AsByteSpan(const S: UnicodeString): TByteSpan; overload; inline;
function AsByteSpan(const S: TStringView): TByteSpan; overload; inline;
function AsByteSpan(const S: TStringView16): TByteSpan; overload; inline;
function AsByteSpan(const A: TByteArray): TByteSpan; overload; inline;
{ and to be written }
function AsWritableByteSpan(var S: RawByteString): TByteSpan; overload; inline;
{ the same bytes, seen as characters }
function AsStringView(const Bytes: TByteSpan): TStringView; inline;
{ the same bytes? }
function SpansEqual(const A, B: TByteSpan): Boolean;

implementation

constructor TSpan<T>.Create(AData: Pointer; ALen: SizeInt);
begin
  { a negative length would pass for a very large one below }
  CHECK(ALen >= 0);
  Data := AData;
  Len := ALen;
end;

function TSpan<T>.GetItem(I: SizeInt): T;
begin
  { compared without a sign, so that one comparison finds both what is below 0
    and what is beyond the end }
  if SizeUInt(I) >= SizeUInt(Len) then RunError(201);
  Result := Data[I];
end;

procedure TSpan<T>.SetItem(I: SizeInt; const Value: T);
begin
  if SizeUInt(I) >= SizeUInt(Len) then RunError(201);
  Data[I] := Value;
end;

function TSpan<T>.Empty: Boolean;
begin
  Result := Len = 0;
end;

function TSpan<T>.SizeBytes: SizeInt;
begin
  Result := Len * SizeOf(T);
end;

function TSpan<T>.First(Count: SizeInt): TSpan<T>;
begin
  { this also catches a negative Count, which is very large without its sign }
  if SizeUInt(Count) > SizeUInt(Len) then RunError(201);
  Result.Data := Data;
  Result.Len := Count;
end;

function TSpan<T>.Last(Count: SizeInt): TSpan<T>;
begin
  if SizeUInt(Count) > SizeUInt(Len) then RunError(201);
  Result.Data := Data + (Len - Count);
  Result.Len := Count;
end;

function TSpan<T>.Subspan(Start, Count: SizeInt): TSpan<T>;
begin
  { Start may be Len: then there is nothing left }
  if SizeUInt(Start) > SizeUInt(Len) then RunError(201);
  if Count = npos then Count := Len - Start
  { Len - Start cannot be below 0 here, and nothing is added that could
    overflow }
  else if SizeUInt(Count) > SizeUInt(Len - Start) then RunError(201);
  Result.Data := Data + Start;
  Result.Len := Count;
end;

function TSpan<T>.TakeFirst(Count: SizeInt): TSpan<T>;
begin
  { checks Count, so that the two lines after it are safe }
  Result := First(Count);
  Data := Data + Count;
  Len := Len - Count;
end;

procedure TSpan<T>.CopyFrom(const Other: TSpan<T>);
begin
  CHECK(Len = Other.Len);
  CopyPrefixFrom(Other);
end;

procedure TSpan<T>.CopyPrefixFrom(const Other: TSpan<T>);
var I: SizeInt;
begin
  CHECK(Len >= Other.Len);
  if Other.Len = 0 then Exit;
  { plain bytes in one go. Move is right for those that overlap }
  if not IsManagedType(T) then Move(Other.Data^, Data^, Other.Len * SizeOf(T))
  { strings and the like have to be counted }
  else if PtrUInt(Data) <= PtrUInt(Other.Data) then
    for I := 0 to Other.Len - 1 do Data[I] := Other.Data[I]
  else
    { from the end, when the target lies behind the source: otherwise it would
      write over what is still to be read }
    for I := Other.Len - 1 downto 0 do Data[I] := Other.Data[I];
end;

function ByteSpan(Data: Pointer; Len: SizeInt): TByteSpan;
begin
  Result := TByteSpan.Create(Data, Len);
end;

function AsByteSpan(const S: RawByteString): TByteSpan;
begin
  Result.Data := Pointer(S);
  { in bytes: the length of a UnicodeString counts units of two }
  Result.Len := Length(S);
end;

function AsByteSpan(const S: UnicodeString): TByteSpan;
begin
  Result.Data := Pointer(S);
  Result.Len := Length(S) * 2;
end;

function AsByteSpan(const S: TStringView): TByteSpan;
begin
  Result := TByteSpan.Create(S.Data, S.Len);
end;

function AsByteSpan(const S: TStringView16): TByteSpan;
begin
  Result := TByteSpan.Create(S.Data, S.Len * 2);
end;

function AsByteSpan(const A: TByteArray): TByteSpan;
begin
  Result.Data := Pointer(A);
  Result.Len := Length(A);
end;

function AsWritableByteSpan(var S: RawByteString): TByteSpan;
begin
  { others may have the same string, and must not see what is written }
  UniqueString(AnsiString(S));
  Result := AsByteSpan(S);
end;

function AsStringView(const Bytes: TByteSpan): TStringView;
begin
  { an empty text must have an address all the same: nil would mean that there
    is none }
  if Bytes.Len = 0 then Result := SV('') else Result := SV(PAnsiChar(Bytes.Data), Bytes.Len);
end;

function SpansEqual(const A, B: TByteSpan): Boolean;
begin
  { CompareByte must not be given nil, which an empty one may have }
  Result := (A.Len = B.Len) and ((A.Len = 0) or (CompareByte(A.Data^, B.Data^, A.Len) = 0));
end;

end.
