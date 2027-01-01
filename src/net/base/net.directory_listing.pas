{ net.directory_listing - the page that shows what is in a folder. Ported from net/base/directory_listing.cc and
  dir_header.html, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: the page is written as it is to be seen, with everything in order: first the folders, then the
  files. In the original a script on the page makes the rows, and sorts them when somebody presses on the head of a
  column. There are no little pictures in front of the names, and a folder has a / behind its name instead. }
unit net.directory_listing;

{$mode delphi}{$H+}

interface

uses
  blaise.platform;

{ Path: with a / at its end. Names may come in any order }
function GetDirectoryListing(const Path: RawByteString; const Names: TPlatformNames): RawByteString;
{ A number of bytes as people read it, such as 1.5 kB }
function GetSizeString(Bytes: Int64): RawByteString;

implementation

uses
  SysUtils, base.time.time;

function GetSizeString(Bytes: Int64): RawByteString;
const
  kUnits: array[0..5] of RawByteString = (' B', ' kB', ' MB', ' GB', ' TB', ' PB');
var
  Amount: Double;
  Tenths: Int64;
  I: LongInt;
begin
  Amount := Bytes;
  I := 0;
  while (Amount >= 1024) and (I < High(kUnits)) do
  begin
    Amount := Amount / 1024;
    Inc(I);
  end;
  { small numbers with one place behind the point }
  if (I > 0) and (Amount < 100) then
  begin
    Tenths := Round(Amount * 10);
    Result := IntToStr(Tenths div 10) + '.' + IntToStr(Tenths mod 10);
  end
  else
    Result := IntToStr(Round(Amount));
  Result := Result + kUnits[I];
end;

{ What has a meaning in HTML, written so that it has none. Any name may be in a folder. }
function Escaped(const Text: RawByteString): RawByteString;
begin
  Result := StringReplace(Text, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

{ The name as a part of an address. }
function EscapedPath(const Name: RawByteString): RawByteString;
var
  C: AnsiChar;
begin
  Result := '';
  for C in Name do
    if C in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.', '~'] then
      Result := Result + C
    else
      Result := Result + '%' + IntToHex(Ord(C), 2);
end;

function IsBefore(const A, B: TPlatformName): Boolean;
var
  Order: LongInt;
begin
  if A.IsFolder <> B.IsFolder then
    Exit(A.IsFolder);
  Order := CompareText(A.Name, B.Name);
  { the same but for capitals }
  if Order = 0 then
    Order := CompareStr(A.Name, B.Name);
  Result := Order < 0;
end;

{ Shell's way: compares over long distances first, which is fast enough for tens of thousands of names. }
procedure Sort(var Names: TPlatformNames);
var
  Gap, I, K: SizeInt;
  Name: TPlatformName;
begin
  Gap := 1;
  while Gap < Length(Names) div 3 do
    Gap := 3 * Gap + 1;
  while Gap > 0 do
  begin
    for I := Gap to High(Names) do
    begin
      Name := Names[I];
      K := I;
      while (K >= Gap) and IsBefore(Name, Names[K - Gap]) do
      begin
        Names[K] := Names[K - Gap];
        Dec(K, Gap);
      end;
      Names[K] := Name;
    end;
    Gap := Gap div 3;
  end;
end;

{ by the clock on the wall }
function DateText(Seconds: Int64): RawByteString;
var
  E: TTime.TExploded;
begin
  if Seconds = 0 then
    Exit('');
  TTime.FromTimeT(Seconds).LocalExplode(E);
  Result := Format('%.4d-%.2d-%.2d %.2d:%.2d', [E.year, E.month, E.day_of_month, E.hour, E.minute]);
end;

function GetDirectoryListing(const Path: RawByteString; const Names: TPlatformNames): RawByteString;
var
  Sorted: TPlatformNames;
  Name: TPlatformName;
  Slash, Size, Around: RawByteString;
begin
  Sorted := Copy(Names);
  Sort(Sorted);
  Result := '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="color-scheme" content="light dark">' +
    '<title>Index of ' + Escaped(Path) + '</title><style>' +
    'h1{border-bottom:1px solid #c0c0c0;margin-bottom:10px;padding-bottom:10px;white-space:nowrap}' +
    'table{border-collapse:collapse}th{text-align:start}' +
    '.details{padding-inline-start:2em;text-align:end;white-space:nowrap}' +
    'a{text-decoration:none}a:hover{text-decoration:underline}</style></head><body>' +
    '<h1>Index of ' + Escaped(Path) + '</h1>';
  { Around a drive of Windows, /C:/, is the folder with all drives. The rules for addresses would keep .. within it. }
  Around := '..';
  if (Length(Path) = 4) and (Path[3] = ':') then
    Around := 'file:///';
  if Path <> '/' then
    Result := Result + '<p><a href="' + Around + '">[parent directory]</a></p>';
  Result := Result + '<table><thead><tr><th>Name</th><th class="details">Size</th>' +
    '<th class="details">Date modified</th></tr></thead><tbody>';
  for Name in Sorted do
  begin
    Slash := '';
    Size := '';
    if Name.IsFolder then
      Slash := '/'
    else
      Size := GetSizeString(Name.Size);
    { With ./ in front, as a name such as C: would be taken for the beginning of a whole address. }
    Result := Result + '<tr><td><a href="./' + EscapedPath(Name.Name) + Slash + '">' + Escaped(Name.Name) + Slash +
      '</a></td><td class="details">' + Size + '</td><td class="details">' + DateText(Name.Modified) + '</td></tr>'#10;
  end;
  Result := Result + '</tbody></table></body></html>';
end;

end.
