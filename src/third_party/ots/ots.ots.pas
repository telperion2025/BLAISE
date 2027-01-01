{ ots.ots - looks whether a font from the network is whole, and unpacks it.
  After src/ots.cc of the OpenType Sanitizer, commit 46bea9879127 (which
  Chromium 150 has), and third_party/blink/renderer/platform/fonts/
  web_font_decoder.cc. Copyright (c) 2009-2017 The OTS Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/ots.txt.

  What is different here:
  - It looks at the file and at its table of tables, but not into the tables:
    who reads those here checks each offset himself.
  - There are no messages. }
unit ots.ots;

{$mode delphi}{$H+}{$Q-}{$R-}

interface

uses SysUtils;

{ From a font as it is, or packed as WOFF or WOFF2. False if it is damaged, or something else }
function ProcessFont(const Data: TBytes; out Font: TBytes): Boolean;

implementation

uses skrifa.font_data, zlib.zutil, zlib.inflate, woff2.woff2_dec;

const
  { wOFF and ttcf, as numbers }
  kWoffSignature = $774F4646;
  kCollection = $74746366;
  { the largest table, and the largest font, that is unpacked: so no small file
    can fill the memory }
  kMaxDecompressedTableSize = 30 * 1024 * 1024;
  kMaxSize = 128 * 1024 * 1024;

type
  { where a table is in the file. If it is not packed both lengths are the
    same }
  TTableEntry = record
    Tag, Offset, Length, UncompressedLength: LongWord;
  end;
  TTableEntries = TArray<TTableEntry>;

{ version 1.0, OTTO or true: the three ways a font can begin }
function IsKnownVersion(Version: LongWord): Boolean;
begin
  Result := (Version = $10000) or (Version = $4F54544F) or (Version = $74727565);
end;

{ up to the next multiple of 4, where the next table may begin }
function Round4(Value: QWord): QWord; inline;
begin
  Result := (Value + 3) and not QWord(3);
end;

{ what each font must have }
function HasRequired(const Tables: TTableEntries): Boolean;
const
  { without these tables no text can be written with the font }
  kRequired: array[0..7] of array[0..3] of AnsiChar = ('cmap', 'head', 'hhea', 'hmtx', 'maxp', 'name', 'OS/2',
    'post');

  function Has(const Name: AnsiString): Boolean;
  var Table: TTableEntry;
  begin
    for Table in Tables do
      if Table.Tag = FontTag(Name) then Exit(True);
    Result := False;
  end;

var I: LongInt;
begin
  for I := 0 to High(kRequired) do
    if not Has(kRequired[I]) then Exit(False);
  { the outlines or pictures of the glyphs, in one of the four formats }
  Result := Has('glyf') and Has('loca') or Has('CFF ') or Has('CFF2') or Has('CBDT') and Has('CBLC');
end;

{ End_: where the table of tables ends }
function AreTablesSound(const Tables: TTableEntries; Size, End_: SizeInt): Boolean;
var I, J: LongInt; Total: QWord;
begin
  Total := 0;
  for I := 0 to High(Tables) do
    with Tables[I] do
    begin
      { a table begins at a multiple of 4, lies within the file, and does not
        shrink when unpacked }
      if (Offset and 3 <> 0) or (Offset < QWord(End_)) or (Length < 1) or (QWord(Offset) + Length > QWord(Size)) or
        (UncompressedLength < Length) then Exit(False);
      if UncompressedLength > Length then
      begin
        if UncompressedLength > kMaxDecompressedTableSize then Exit(False);
        Inc(Total, UncompressedLength);
      end;
      { no two tables may share a byte }
      for J := 0 to I - 1 do
        if (Offset < QWord(Tables[J].Offset) + Tables[J].Length) and (Tables[J].Offset < QWord(Offset) + Length) then
          Exit(False);
    end;
  Result := (Total <= kMaxSize) and HasRequired(Tables);
end;

function ProcessTTF(const Data: TBytes): Boolean;
var Source: TFontData; Tables: TTableEntries; I, Count: LongInt;
begin
  { a font that is not packed: only its tables are checked }
  Source := TFontData.Create(@Data[0], Length(Data));
  Count := Source.U16(4);
  if not IsKnownVersion(Source.U32(0)) or (Count < 1) or (Count >= 4096) or not Source.Has(12, Count * 16) then
    Exit(False);
  SetLength(Tables, Count);
  { each entry has 16 bytes: name, checksum, place and length }
  for I := 0 to Count - 1 do
  begin
    Tables[I].Tag := Source.U32(12 + I * 16);
    Tables[I].Offset := Source.U32(20 + I * 16);
    Tables[I].Length := Source.U32(24 + I * 16);
    Tables[I].UncompressedLength := Tables[I].Length;
  end;
  Result := AreTablesSound(Tables, Length(Data), 12 + Count * 16);
end;

{ writes a number with its highest byte first, as fonts have it }
procedure PutU32(var Bytes: TBytes; At: SizeInt; Value: LongWord);
begin
  Bytes[At] := Byte(Value shr 24);
  Bytes[At + 1] := Byte(Value shr 16);
  Bytes[At + 2] := Byte(Value shr 8);
  Bytes[At + 3] := Byte(Value);
end;

function ProcessWOFF(const Data: TBytes; out Font: TBytes): Boolean;
var
  Source: TFontData;
  Tables: TTableEntries;
  I, Count, Last, Log: LongInt;
  Total, Finish: QWord;
  Place, Size: SizeInt;

  { of the texts behind the tables }
  function Follows(At: SizeInt): Boolean;
  var Offset: LongWord;
  begin
    Offset := Source.U32(At);
    if Offset = 0 then Exit(True);
    Result := Finish = Offset;
    Finish := Round4(QWord(Offset) + Source.U32(At + 4));
  end;

begin
  Result := False;
  { the header has 44 bytes: among them the version, the length of the file and
    the number of tables }
  Source := TFontData.Create(@Data[0], Length(Data));
  Count := Source.U16(12);
  if not IsKnownVersion(Source.U32(4)) or (Source.U32(8) <> LongWord(Length(Data))) or (Count = 0) or
    (Source.U16(14) <> 0) or not Source.Has(44, Count * 20) then Exit;
  SetLength(Tables, Count);
  Total := 12 + 16 * Count;
  Last := 0;
  { each entry has 20 bytes. The one that lies last is remembered }
  for I := 0 to Count - 1 do
  begin
    Tables[I].Tag := Source.U32(44 + I * 20);
    Tables[I].Offset := Source.U32(48 + I * 20);
    Tables[I].Length := Source.U32(52 + I * 20);
    Tables[I].UncompressedLength := Source.U32(56 + I * 20);
    Inc(Total, Round4(Tables[I].UncompressedLength));
    if Tables[I].Offset > Tables[Last].Offset then Last := I;
  end;
  { the size that the header promises must be right }
  if (Source.U32(16) <> Total) or not AreTablesSound(Tables, Length(Data), 44 + Count * 20) then Exit;
  { behind the last table come the metadata, the private data, and the end }
  Finish := Round4(QWord(Tables[Last].Offset) + Tables[Last].Length);
  if not Follows(24) or not Follows(36) or (Finish <> Round4(Length(Data))) then Exit;
  { now the unpacked font is written: first its header, with the numbers for a
    binary search }
  SetLength(Font, Total);
  FillChar(Font[0], Total, 0);
  Log := 0;
  while 2 shl Log <= Count do Inc(Log);
  PutU32(Font, 0, Source.U32(4));
  PutU32(Font, 4, LongWord(Count) shl 16 or LongWord(16 shl Log));
  PutU32(Font, 8, LongWord(Log) shl 16 or LongWord(Count * 16 - 16 shl Log));
  Place := 12 + 16 * Count;
  { then the entries with their checksums, and each table }
  for I := 0 to Count - 1 do
  begin
    PutU32(Font, 12 + I * 16, Tables[I].Tag);
    PutU32(Font, 16 + I * 16, Source.U32(60 + I * 20));
    PutU32(Font, 20 + I * 16, Place);
    PutU32(Font, 24 + I * 16, Tables[I].UncompressedLength);
    Size := Tables[I].UncompressedLength;
    { a table that did not get smaller stands there as it is }
    if Size = SizeInt(Tables[I].Length) then Move(Data[Tables[I].Offset], Font[Place], Size)
    else if (uncompress(@Font[Place], Size, @Data[Tables[I].Offset], Tables[I].Length) <> Z_OK) or
      (Size <> SizeInt(Tables[I].UncompressedLength)) then Exit;
    Inc(Place, Round4(Size));
  end;
  Result := True;
end;

function ProcessFont(const Data: TBytes; out Font: TBytes): Boolean;
var Source: TFontData;
begin
  Font := nil;
  { too short even for a header }
  if Length(Data) < 12 then Exit(False);
  Source := TFontData.Create(@Data[0], Length(Data));
  { the first four bytes tell the format }
  case Source.U32(0) of
    kWoffSignature: Result := ProcessWOFF(Data, Font);
    { of a collection only the first is used }
    kWoff2Signature:
      Result := ConvertWOFF2ToTTF(Data, Font) and ((Source.U32(4) = kCollection) or ProcessTTF(Font));
    { a collection is used as it is }
    kCollection:
    begin
      Font := Data;
      Result := True;
    end;
    { all else must be a font without packing }
    else
    begin
      Font := Data;
      Result := ProcessTTF(Data);
    end;
  end;
  if not Result then Font := nil;
end;

end.
