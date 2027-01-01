{ icu.uresbund - ICU's resource bundles: what Chromium knows about languages, countries, currencies, units, dates and
  the order of words. After uresdata.cpp and uresbund.cpp of ICU 78.3. Copyright (c) 1999 and later Unicode, Inc. and
  others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here:
  - The data are Chromium's, but packed by language with tools/locales.py. A language is unpacked when it is first
    asked for, and then stays.
  - A bundle is only read: which bundle to look into next is for icu.uloc to say.
  - The numbers in the data are little-endian, as all processors are that BLAISE runs on. }
unit icu.uresbund;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

type
  { one file of ICU's data, such as curr/de.res }
  PResourceBundle = ^TResourceBundle;
  TResourceBundle = record
    { as in curr/de }
    Name: RawByteString;
    { where offsets count from }
    Root: PByte;
    { the texts and short lists, which are of 16 bits }
    Units16: PWord;
    { names below this offset are its own, the others lie in the pool that a whole folder shares }
    LocalKeyLimit: LongInt;
    { and the same for texts, by number and by short number }
    PoolStringLimit, PoolStringLimit16: LongInt;
    PoolKeys: PAnsiChar;
    PoolUnits16: PWord;
  end;

  TResourceKind = (kNone, kText, kBinary, kTable, kAlias, kArray, kInteger, kIntegers);

  { one thing in a bundle }
  TResource = record
  private
    { of the kind and the place of the thing, as in the file }
    Handle: LongWord;
    function Locate(Index: LongInt; out IsTable: Boolean; out Item: TResource): Boolean;
    function KeyAt(Index: LongInt): PAnsiChar;
  public
    { nil if there is no such thing }
    Bundle: PResourceBundle;
    function Exists: Boolean; inline;
    function Kind: TResourceKind;
    { how many things are in a table or an array, or how many numbers in a list of them }
    function Count: LongInt;
    { the name of a thing in a table }
    function Key(Index: LongInt): RawByteString;
    { a thing in a table or an array }
    function Item(Index: LongInt): TResource;
    { the thing in a table with this name }
    function Get(const Name: RawByteString): TResource;
    { what a text or an alias says. A list of texts gives its first one }
    function Text: UnicodeString;
    { the same if there are only ASCII characters in it }
    function Ascii: RawByteString;
    { a whole number, with its sign }
    function Int: LongInt;
    { one of a list of numbers }
    function IntAt(Index: LongInt): LongInt;
    { bytes of a table of ICU's }
    function Bytes(out Size: LongInt): PByte;
  end;

{ Name is as in de_AT, and Folder one of '', 'coll', 'curr', 'lang', 'region', 'unit' and 'zone'. nil if there is no
  such file. One that is only another name for a second file gives that one }
function OpenBundle(const Folder, Name: RawByteString): PResourceBundle;
{ whether there is one of exactly this name }
function BundleExists(const Folder, Name: RawByteString): Boolean;
function RootOf(Bundle: PResourceBundle): TResource;
{ the bytes of another kind of file, such as coll/ucadata.icu }
function DataFile(const Name: RawByteString; out Size: LongInt): PByte;

{ only for text that is known to be ASCII }
function AsciiText(const S: UnicodeString): RawByteString;
function WideText(const S: RawByteString): UnicodeString;

implementation

uses
  base.base64, base.strings.string_view, compression_utils;

type
  TGroup = record
    Name: string[7];
    First, Count: LongInt;
  end;

const
{$I icu.uresbund_data.inc}

type
  { one file in an unpacked group }
  TDataFile = record
    Name: RawByteString;
    Data: PByte;
    Size: LongInt;
    { made when it is first opened }
    Bundle: PResourceBundle;
  end;

  TUnpacked = record
    IsUnpacked: Boolean;
    { holds the bytes of all its files }
    Blob: Pointer;
    { in alphabetical order }
    Files: array of TDataFile;
  end;

var
  Unpacked: array[0..High(kGroups)] of TUnpacked;

const
  { the kinds of things, as they are in the files }
  URES_STRING = 0;
  URES_BINARY = 1;
  URES_TABLE = 2;
  URES_ALIAS = 3;
  URES_TABLE32 = 4;
  URES_TABLE16 = 5;
  URES_STRING_V2 = 6;
  URES_INT = 7;
  URES_ARRAY = 8;
  URES_ARRAY16 = 9;
  URES_INT_VECTOR = 14;

  { nothing has this number }
  RES_BOGUS = $FFFFFFFF;

{ --- the files --- }

function AsciiText(const S: UnicodeString): RawByteString;
var
  I: SizeInt;
begin
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := AnsiChar(Byte(Ord(S[I])));
end;

function WideText(const S: RawByteString): UnicodeString;
var
  I: SizeInt;
begin
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := WideChar(Byte(S[I]));
end;

{ -1, 0 or 1, by the values of the bytes and never by a language }
function CompareNames(const A, B: RawByteString): LongInt;
var
  Shorter, Order: SizeInt;
begin
  Shorter := Length(A);
  if Length(B) < Shorter then
    Shorter := Length(B);
  Order := 0;
  if Shorter > 0 then
    Order := CompareByte(A[1], B[1], Shorter);
  { if one begins with the other, the shorter one comes first }
  if Order = 0 then
    Order := Length(A) - Length(B);
  Result := Ord(Order > 0) - Ord(Order < 0);
end;

{ in which group a file is. tools/locales.py has the same rule }
function GroupOf(const Name: RawByteString): LongInt;
var
  Slash, Dot, I, Low_, High_, Middle: SizeInt;
  Language: RawByteString;
begin
  Slash := Pos('/', Name);
  { the language is the two or three small letters before a line or the point }
  I := Slash + 1;
  while (I <= Length(Name)) and (Name[I] in ['a'..'z']) do
    Inc(I);
  Language := '';
  Dot := Pos('.res', Name);
  if (Dot > 0) and (I <= Length(Name)) and (Name[I] in ['_', '.']) and (I - Slash - 1 in [2, 3]) then
    Language := System.Copy(Name, Slash + 1, I - Slash - 1);
  if System.Copy(Name, 1, 5) = 'coll/' then
  begin
    { three languages have so many characters that their order is packed alone }
    if (Language <> 'zh') and (Language <> 'ko') and (Language <> 'ja') then
      Language := '';
    Language := 'coll' + Language;
  end
  else if Language = 'en' then
    Language := '';
  Low_ := 0;
  High_ := High(kGroups);
  while Low_ <= High_ do
  begin
    Middle := (Low_ + High_) div 2;
    case CompareNames(kGroups[Middle].Name, Language) of
      0: Exit(Middle);
      -1: Low_ := Middle + 1;
    else
      High_ := Middle - 1;
    end;
  end;
  Result := -1;
end;

procedure Unpack(Group: LongInt);
var
  Text, Packed_, Blob: RawByteString;
  I, N, At: SizeInt;
  U: ^TUnpacked;
  Base: PByte;
begin
  U := @Unpacked[Group];
  U.IsUnpacked := True;
  { the rows are one long text in base64 }
  SetLength(Text, SizeInt(kGroups[Group].Count) * SizeOf(kPacked[0]));
  N := 0;
  for I := kGroups[Group].First to kGroups[Group].First + kGroups[Group].Count - 1 do
  begin
    Move(kPacked[I][1], Text[N + 1], Length(kPacked[I]));
    Inc(N, Length(kPacked[I]));
  end;
  SetLength(Text, N);
  Blob := '';
  if not Base64Decode(SV(Text), Packed_) or not GzipUncompress(Packed_, Blob) then
    RunError(204);
  { kept at a place that never moves. GetMem gives at least a multiple of 16 }
  GetMem(U.Blob, Length(Blob));
  Move(Blob[1], U.Blob^, Length(Blob));
  Base := U.Blob;
  { first comes how many files there are, and then the start and the name of each }
  SetLength(U.Files, PLongWord(Base)^);
  At := 4;
  for I := 0 to High(U.Files) do
  begin
    U.Files[I].Data := Base + Unaligned(PLongWord(Base + At)^);
    SetLength(U.Files[I].Name, Base[At + 4]);
    Move(Base[At + 5], U.Files[I].Name[1], Base[At + 4]);
    Inc(At, 5 + Base[At + 4]);
    if I > 0 then
      U.Files[I - 1].Size := U.Files[I].Data - U.Files[I - 1].Data;
  end;
  U.Files[High(U.Files)].Size := Base + Length(Blob) - U.Files[High(U.Files)].Data;
end;

{ Name is with its folder and what comes behind the point. nil if there is none }
function FindFile(const Name: RawByteString): Pointer;
var
  Group, Low_, High_, Middle: SizeInt;
  U: ^TUnpacked;
begin
  Group := GroupOf(Name);
  if Group < 0 then
    Exit(nil);
  U := @Unpacked[Group];
  if not U.IsUnpacked then
    Unpack(Group);
  Low_ := 0;
  High_ := High(U.Files);
  while Low_ <= High_ do
  begin
    Middle := (Low_ + High_) div 2;
    case CompareNames(U.Files[Middle].Name, Name) of
      0: Exit(@U.Files[Middle]);
      -1: Low_ := Middle + 1;
    else
      High_ := Middle - 1;
    end;
  end;
  Result := nil;
end;

{ behind the header that all of ICU's files have }
function DataFile(const Name: RawByteString; out Size: LongInt): PByte;
var
  F: ^TDataFile;
  Header: LongInt;
begin
  Size := 0;
  F := FindFile(Name);
  if F = nil then
    Exit(nil);
  Header := PWord(F.Data)^;
  Result := F.Data + Header;
  Size := F.Size - Header;
end;

{ res_init: finds out where in the file everything is }
function OpenFile(const FullName: RawByteString): PResourceBundle;
var
  F: ^TDataFile;
  Pool, B: PResourceBundle;
  Indexes: PLongInt;
  IndexLength, Attributes: LongInt;
  Folder: RawByteString;
begin
  F := FindFile(FullName + '.res');
  if F = nil then
    Exit(nil);
  if F.Bundle <> nil then
    Exit(F.Bundle);
  New(B);
  Initialize(B^);
  B.Name := FullName;
  B.Root := F.Data + PWord(F.Data)^;
  Indexes := PLongInt(B.Root) + 1;
  IndexLength := Indexes[0] and $FF;
  { a few of the numbers have been spread over what was free }
  Attributes := Indexes[5];
  B.PoolStringLimit := LongInt(LongWord(Indexes[0]) shr 8) or ((Attributes and $F000) shl 12);
  B.PoolStringLimit16 := LongWord(Attributes) shr 16;
  B.LocalKeyLimit := 0;
  if Indexes[1] > 1 + IndexLength then
    B.LocalKeyLimit := Indexes[1] shl 2;
  B.Units16 := PWord(B.Root + Indexes[1] * 4);
  B.PoolKeys := nil;
  B.PoolUnits16 := nil;
  F.Bundle := B;
  if Attributes and 4 <> 0 then
  begin
    { each folder has a pool of its own }
    Folder := System.Copy(FullName, 1, Pos('/', FullName));
    Pool := OpenFile(Folder + 'pool');
    Indexes := PLongInt(Pool.Root) + 1;
    B.PoolKeys := PAnsiChar(Indexes + (Indexes[0] and $FF));
    B.PoolUnits16 := Pool.Units16;
  end;
  Result := B;
end;

function FullNameOf(const Folder, Name: RawByteString): RawByteString;
begin
  Result := Name;
  if Folder <> '' then
    Result := Folder + '/' + Name;
end;

function BundleExists(const Folder, Name: RawByteString): Boolean;
begin
  Result := FindFile(FullNameOf(Folder, Name) + '.res') <> nil;
end;

function OpenBundle(const Folder, Name: RawByteString): PResourceBundle;
var
  Alias: TResource;
begin
  Result := OpenFile(FullNameOf(Folder, Name));
  if Result = nil then
    Exit;
  { such as zh_TW, which is zh_Hant_TW }
  Alias := RootOf(Result).Get('%%ALIAS');
  if Alias.Exists then
    Result := OpenBundle(Folder, Alias.Ascii);
end;

function RootOf(Bundle: PResourceBundle): TResource;
begin
  Result.Bundle := Bundle;
  Result.Handle := 0;
  if Bundle <> nil then
    Result.Handle := PLongWord(Bundle.Root)^;
end;

{ --- what is in them --- }

function TResource.Exists: Boolean;
begin
  Result := Bundle <> nil;
end;

function TResource.Kind: TResourceKind;
begin
  if Bundle = nil then
    Exit(TResourceKind.kNone);
  case Handle shr 28 of
    URES_STRING, URES_STRING_V2: Result := TResourceKind.kText;
    URES_BINARY: Result := TResourceKind.kBinary;
    URES_TABLE, URES_TABLE32, URES_TABLE16: Result := TResourceKind.kTable;
    URES_ALIAS: Result := TResourceKind.kAlias;
    URES_ARRAY, URES_ARRAY16: Result := TResourceKind.kArray;
    URES_INT: Result := TResourceKind.kInteger;
    URES_INT_VECTOR: Result := TResourceKind.kIntegers;
  else
    Result := TResourceKind.kNone;
  end;
end;

function TResource.Count: LongInt;
var
  Offset: LongWord;
begin
  if Bundle = nil then
    Exit(0);
  Offset := Handle and $0FFFFFFF;
  { an empty one has no place }
  if (Offset = 0) and not (Handle shr 28 in [URES_TABLE16, URES_ARRAY16]) then
    Exit(0);
  case Handle shr 28 of
    URES_TABLE: Result := PWord(Bundle.Root + Offset * 4)^;
    URES_TABLE32, URES_ARRAY, URES_INT_VECTOR, URES_BINARY: Result := PLongInt(Bundle.Root + Offset * 4)^;
    URES_TABLE16, URES_ARRAY16: Result := Bundle.Units16[Offset];
  else
    Result := 0;
  end;
end;

{ a text that is given by a short number }
function Handle16(Bundle: PResourceBundle; Short: LongInt): LongWord; inline;
begin
  if Short >= Bundle.PoolStringLimit16 then
    Inc(Short, Bundle.PoolStringLimit - Bundle.PoolStringLimit16);
  Result := (URES_STRING_V2 shl 28) or LongWord(Short);
end;

{ the thing with this number in a table or an array. False if this is neither }
function TResource.Locate(Index: LongInt; out IsTable: Boolean; out Item: TResource): Boolean;
var
  Offset: LongWord;
  P: PByte;
  P16: PWord;
  N: LongInt;
begin
  Item.Bundle := Bundle;
  Item.Handle := RES_BOGUS;
  Result := True;
  IsTable := True;
  Offset := Handle and $0FFFFFFF;
  P := Bundle.Root + Offset * 4;
  P16 := Bundle.Units16 + Offset;
  case Handle shr 28 of
    URES_TABLE:
      begin
        N := PWord(P)^;
        { the names are of 16 bits. If their number is even, two bytes are left out behind them }
        Inc(P, 2 + 2 * N + 2 * (not N and 1));
        Item.Handle := PLongWord(P)[Index];
      end;
    URES_TABLE32:
      begin
        N := PLongInt(P)^;
        Item.Handle := PLongWord(P)[1 + N + Index];
      end;
    URES_TABLE16:
      Item.Handle := Handle16(Bundle, P16[1 + P16[0] + Index]);
    URES_ARRAY:
      begin
        IsTable := False;
        Item.Handle := PLongWord(P)[1 + Index];
      end;
    URES_ARRAY16:
      begin
        IsTable := False;
        Item.Handle := Handle16(Bundle, P16[1 + Index]);
      end;
  else
    Item.Bundle := nil;
    Result := False;
  end;
end;

{ the name of a thing in a table, of its own or in the pool }
function TResource.KeyAt(Index: LongInt): PAnsiChar;
var
  Offset: LongInt;
begin
  case Handle shr 28 of
    URES_TABLE: Offset := PWord(Bundle.Root + (Handle and $0FFFFFFF) * 4)[1 + Index];
    URES_TABLE16: Offset := Bundle.Units16[(Handle and $0FFFFFFF) + 1 + LongWord(Index)];
    URES_TABLE32:
      begin
        Offset := PLongInt(Bundle.Root + (Handle and $0FFFFFFF) * 4)[1 + Index];
        { here the highest bit says that the pool is meant }
        if Offset >= 0 then
          Exit(PAnsiChar(Bundle.Root) + Offset);
        Exit(Bundle.PoolKeys + (Offset and $7FFFFFFF));
      end;
  else
    Exit('');
  end;
  if Offset < Bundle.LocalKeyLimit then
    Result := PAnsiChar(Bundle.Root) + Offset
  else
    Result := Bundle.PoolKeys + (Offset - Bundle.LocalKeyLimit);
end;

function TResource.Key(Index: LongInt): RawByteString;
begin
  Result := KeyAt(Index);
end;

function TResource.Item(Index: LongInt): TResource;
var
  IsTable: Boolean;
begin
  if (Bundle = nil) or (Index < 0) or (Index >= Count) then
  begin
    Result.Bundle := nil;
    Result.Handle := RES_BOGUS;
    Exit;
  end;
  Locate(Index, IsTable, Result);
end;

function TResource.Get(const Name: RawByteString): TResource;
var
  Low_, High_, Middle: LongInt;
  A, B: PAnsiChar;
begin
  Result.Bundle := nil;
  Result.Handle := RES_BOGUS;
  if Kind <> TResourceKind.kTable then
    Exit;
  { the names are in alphabetical order }
  Low_ := 0;
  High_ := Count - 1;
  while Low_ <= High_ do
  begin
    Middle := (Low_ + High_) div 2;
    A := KeyAt(Middle);
    B := PAnsiChar(Name);
    while (A^ <> #0) and (A^ = B^) do
    begin
      Inc(A);
      Inc(B);
    end;
    if A^ = B^ then
      Exit(Item(Middle));
    if A^ < B^ then
      Low_ := Middle + 1
    else
      High_ := Middle - 1;
  end;
end;

function TResource.Text: UnicodeString;
var
  Offset: LongWord;
  P: PWord;
  First, Size: LongInt;
begin
  Result := '';
  if Bundle = nil then
    Exit;
  Offset := Handle and $0FFFFFFF;
  case Handle shr 28 of
    URES_STRING, URES_ALIAS:
      begin
        { with its length in front }
        if Offset = 0 then
          Exit;
        P := PWord(Bundle.Root + Offset * 4);
        Size := PLongInt(P)^;
        Inc(P, 2);
      end;
    URES_STRING_V2:
      begin
        if LongInt(Offset) < Bundle.PoolStringLimit then
          P := Bundle.PoolUnits16 + Offset
        else
          P := Bundle.Units16 + (LongInt(Offset) - Bundle.PoolStringLimit);
        First := P[0];
        { what cannot stand at the start of a text is its length }
        if First and $FC00 <> $DC00 then
        begin
          Size := 0;
          while P[Size] <> 0 do
            Inc(Size);
        end
        else if First < $DFEF then
        begin
          Size := First and $3FF;
          Inc(P);
        end
        else if First < $DFFF then
        begin
          Size := ((First - $DFEF) shl 16) or P[1];
          Inc(P, 2);
        end
        else
        begin
          Size := (LongInt(P[1]) shl 16) or P[2];
          Inc(P, 3);
        end;
      end;
    URES_ARRAY, URES_ARRAY16:
      Exit(Item(0).Text);
  else
    Exit;
  end;
  SetLength(Result, Size);
  if Size > 0 then
    Move(P^, Result[1], Size * 2);
end;

function TResource.Ascii: RawByteString;
begin
  Result := AsciiText(Text);
end;

function TResource.Int: LongInt;
begin
  Result := 0;
  { the number is in the handle itself, in 28 bits }
  if (Bundle <> nil) and (Handle shr 28 = URES_INT) then
    Result := SarLongint(LongInt(Handle shl 4), 4);
end;

function TResource.IntAt(Index: LongInt): LongInt;
begin
  Result := 0;
  if (Kind = TResourceKind.kIntegers) and (Index >= 0) and (Index < Count) then
    Result := PLongInt(Bundle.Root + (Handle and $0FFFFFFF) * 4)[1 + Index];
end;

function TResource.Bytes(out Size: LongInt): PByte;
begin
  Size := 0;
  Result := nil;
  if Kind <> TResourceKind.kBinary then
    Exit;
  Size := Count;
  Result := Bundle.Root + (Handle and $0FFFFFFF) * 4 + 4;
end;

end.
