{ breakdata - takes the rules and dictionaries for breaking text out of
  Chromium's icudtl.dat:  breakdata icudtl.dat folder-for-the-data.
  tools/breaks.sh starts it.

  They are written as they are, only without ICU's header, compressed as gzip
  does it, and in Base64, as Pascal reads that faster than numbers.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program breakdata;

{$mode delphi}{$H+}

uses SysUtils, Classes, base.base64, base.containers.span, compression_utils;

const
  { what is in icudtl.dat, and what it is called in icu.brkiter }
  Rules: array[0..8, 0..1] of string = (('char.brk', 'Character'), ('word.brk', 'Word'), ('line.brk', 'Line'),
    ('line_normal.brk', 'LineNormal'), ('line_loose.brk', 'LineLoose'), ('line_normal_cj.brk', 'LineNormalCj'),
    ('line_loose_cj.brk', 'LineLooseCj'), ('sent.brk', 'Sentence'), ('sent_el.brk', 'SentenceEl'));
  Dictionaries: array[0..3, 0..1] of string = (('thaidict.dict', 'Thai'), ('laodict.dict', 'Lao'),
    ('burmesedict.dict', 'Burmese'), ('khmerdict.dict', 'Khmer'));
  { characters of Base64 on a line, which become a short string each }
  RowLength = 112;

var
  Data: RawByteString;
  Output_: TStringList;

procedure Fail(const What: string);
begin
  WriteLn(ErrOutput, 'breakdata: ', What);
  Halt(1);
end;

{ a number of 32 bits, counted from the first byte as 0 }
function Number(At: SizeInt): LongInt;
begin
  if At + 4 > Length(Data) then Fail('icudtl.dat is too short');
  Result := LEtoN(PLongInt(@Data[At + 1])^);
end;

function Word16(At: SizeInt): LongInt;
begin
  if At + 2 > Length(Data) then Fail('icudtl.dat is too short');
  Result := LEtoN(PWord(@Data[At + 1])^);
end;

{ Behind the header there is how many files there are, then for each where its
  name and where its data is, counted from there }
function FileInside(const Name: string): RawByteString;
var Base, I, N, From, Limit: SizeInt; Found: string;
begin
  Base := Word16(0);
  N := Number(Base);
  for I := 0 to N - 1 do
  begin
    Found := string(PAnsiChar(@Data[Base + Number(Base + 4 + 8 * I) + 1]));
    if not Found.EndsWith('/brkitr/' + Name) then Continue;
    From := Base + Number(Base + 8 + 8 * I);
    { it ends where the next one begins }
    if I < N - 1 then Limit := Base + Number(Base + 16 + 8 * I) else Limit := Length(Data);
    { its own header }
    Inc(From, Word16(From));
    Exit(Copy(Data, From + 1, Limit - From));
  end;
  Fail('there is no ' + Name);
end;

{ one array for each file }
procedure Write_(const Name: string; const Content: RawByteString);
var Packed_, Text: RawByteString; I, Rows: SizeInt; Row: string;
begin
  Packed_ := '';
  { the dictionaries become much smaller }
  if not GzipCompress(Content, Packed_) then Fail('cannot compress ' + Name);
  { which system did it is in the header, and does not matter }
  Packed_[10] := #255;
  Text := Base64Encode(TByteSpan.Create(PByte(Packed_), Length(Packed_)));
  { rounded up, as the last one may be shorter }
  Rows := (Length(Text) + RowLength - 1) div RowLength;
  Output_.Add(Format('  k%s: array[0..%d] of string[%d] = (', [Name, Rows - 1, RowLength]));
  for I := 0 to Rows - 1 do
  begin
    Row := '    ''' + Copy(Text, I * RowLength + 1, RowLength) + '''';
    if I < Rows - 1 then Row := Row + ',' else Row := Row + ');';
    Output_.Add(Row);
  end;
  WriteLn(Name, ': ', Length(Content), ' bytes, compressed ', Length(Packed_));
end;

{ one file of Pascal with several arrays }
procedure WriteAll(const FileName, What: string; const Names: array of string);
var I: SizeInt;
begin
  Output_ := TStringList.Create;
  Output_.Add('{ ' + FileName + ' - ' + What + ', as Chromium has them.');
  Output_.Add('  Made by tools/breaks.sh from Chromium''s icudtl.dat; do not change it here.');
  Output_.Add('  Copyright (c) 1991 and later Unicode, Inc., and others for the dictionaries.');
  Output_.Add('  Unicode licence and others, see THIRD-PARTY.md. }');
  { the name in icudtl.dat, and then the one in Pascal }
  for I := 0 to High(Names) div 2 do Write_(Names[I * 2 + 1], FileInside(Names[I * 2]));
  Output_.SaveToFile(ParamStr(2) + '/' + FileName + '.inc');
  Output_.Free;
end;

{ the pairs one behind the other }
function Flat(const A: array of string): TArray<string>;
var I: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(A));
  for I := 0 to High(A) do Result[I] := A[I];
end;

var
  F: TFileStream; I: SizeInt; Names: TArray<string>;

begin
  if ParamCount <> 2 then Fail('usage: breakdata icudtl.dat to');
  { all of it at once }
  F := TFileStream.Create(ParamStr(1), fmOpenRead);
  SetLength(Data, F.Size);
  F.ReadBuffer(Data[1], Length(Data));
  F.Free;
  Names := nil;
  for I := 0 to High(Rules) do Names := Concat(Names, Flat(Rules[I]));
  WriteAll('icu.brkiter_rules', 'where characters, words, lines and sentences end', Names);
  Names := nil;
  for I := 0 to High(Dictionaries) do Names := Concat(Names, Flat(Dictionaries[I]));
  WriteAll('icu.brkiter_dictionaries', 'the words of languages that are written without spaces', Names);
end.
