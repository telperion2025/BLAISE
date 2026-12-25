{ base.containers.span - what base/containers/span.h is used for: a look at a
  row of things that belong to somebody else. Written for this port; the
  original, Chromium 150.0.7871.323, does much of its work when it is
  compiled, with the kinds of C++'s containers and with sizes that are known.

  Reading or writing outside of it ends the program. A span is good for as
  long as what it looks at is there and is not made longer.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit base.containers.span;

{$mode delphi}{$H+}{$pointermath on}

interface

uses base.strings.string_view;

type
  TSpan<T> = record
  public type
    PT = ^T;
  private
    function GetItem(I: SizeInt): T; inline;
    procedure SetItem(I: SizeInt; const Value: T); inline;
  public
    Data: PT;
    Len: SizeInt;
    constructor Create(AData: Pointer; ALen: SizeInt);
    function Empty: Boolean; inline;
    function SizeBytes: SizeInt; inline;
    { all of these end the program if there is not that much }
    function First(Count: SizeInt): TSpan<T>; inline;
    function Last(Count: SizeInt): TSpan<T>; inline;
    function Subspan(Start: SizeInt; Count: SizeInt = npos): TSpan<T>; inline;
    { cuts the first ones off, and returns them }
    function TakeFirst(Count: SizeInt): TSpan<T>; inline;
    { both must be as long; they may overlap }
    procedure CopyFrom(const Other: TSpan<T>);
    { into the beginning of this one }
    procedure CopyPrefixFrom(const Other: TSpan<T>);
    property Items[I: SizeInt]: T read GetItem write SetItem; default;
  end;

  TByteSpan = TSpan<Byte>;
  TByteArray = array of Byte;

function ByteSpan(Data: Pointer; Len: SizeInt): TByteSpan; inline;
{ the bytes of a text, which is not made one's own first: only to be read }
function AsByteSpan(const S: RawByteString): TByteSpan; overload; inline;
function AsByteSpan(const S: UnicodeString): TByteSpan; overload; inline;
function AsByteSpan(const S: TStringView): TByteSpan; overload; inline;
function AsByteSpan(const S: TStringView16): TByteSpan; overload; inline;
function AsByteSpan(const A: TByteArray): TByteSpan; overload; inline;
{ and to be written }
function AsWritableByteSpan(var S: RawByteString): TByteSpan; overload; inline;
function AsStringView(const Bytes: TByteSpan): TStringView; inline;
{ the same bytes? }
function SpansEqual(const A, B: TByteSpan): Boolean;

implementation

constructor TSpan<T>.Create(AData: Pointer; ALen: SizeInt);
begin
  CHECK(ALen >= 0);
  Data := AData;
  Len := ALen;
end;

function TSpan<T>.GetItem(I: SizeInt): T;
begin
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
  if SizeUInt(Start) > SizeUInt(Len) then RunError(201);
  if Count = npos then Count := Len - Start
  else if SizeUInt(Count) > SizeUInt(Len - Start) then RunError(201);
  Result.Data := Data + Start;
  Result.Len := Count;
end;

function TSpan<T>.TakeFirst(Count: SizeInt): TSpan<T>;
begin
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
  if not IsManagedType(T) then Move(Other.Data^, Data^, Other.Len * SizeOf(T))
  { strings and the like have to be counted }
  else if PtrUInt(Data) <= PtrUInt(Other.Data) then
    for I := 0 to Other.Len - 1 do Data[I] := Other.Data[I]
  else
    for I := Other.Len - 1 downto 0 do Data[I] := Other.Data[I];
end;

function ByteSpan(Data: Pointer; Len: SizeInt): TByteSpan;
begin
  Result := TByteSpan.Create(Data, Len);
end;

function AsByteSpan(const S: RawByteString): TByteSpan;
begin
  Result.Data := Pointer(S);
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
  UniqueString(AnsiString(S));
  Result := AsByteSpan(S);
end;

function AsStringView(const Bytes: TByteSpan): TStringView;
begin
  if Bytes.Len = 0 then Result := SV('') else Result := SV(PAnsiChar(Bytes.Data), Bytes.Len);
end;

function SpansEqual(const A, B: TByteSpan): Boolean;
begin
  Result := (A.Len = B.Len) and ((A.Len = 0) or (CompareByte(A.Data^, B.Data^, A.Len) = 0));
end;

end.
