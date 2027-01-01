{ net.filename_util - from the name of a file to its address and back. Ported from net/base/filename_util.cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here: a name has / between its parts on Windows as well, and begins with one, as blaise.platform
  wants it: /C:/Users. An address with a server in it, such as file://server/share, leads nowhere on any system. The
  original opens it on Windows, but then a page that somebody has saved could make this computer sign in at a server
  elsewhere, only by showing a picture. }
unit net.filename_util;

{$mode delphi}{$H+}

interface

uses
  url.gurl;

{ Path: from the root, with / or, on Windows, with \ between the parts }
function FilePathToFileURL(const Path: RawByteString): TGURL;
{ False if no file can have that address }
function FileURLToFilePath(const Url: TGURL; out Path: RawByteString): Boolean;

implementation

uses
  SysUtils, base.strings.string_view;

function FilePathToFileURL(const Path: RawByteString): TGURL;
var
  C: AnsiChar;
  Text: RawByteString;
begin
  Text := 'file://';
  { C:\Users }
  if (Path <> '') and not (Path[1] in ['/', '\']) then
    Text := Text + '/';
  { What has a meaning in an address, or is thrown away when one is read, is written so that it stays. The rest is done
    by the address itself. }
  for C in Path do
    if (C in ['%', ';', '#', '?', #0..' ']) {$ifndef WINDOWS} or (C = '\') {$endif} then
      Text := Text + '%' + IntToHex(Ord(C), 2)
    else
      Text := Text + C;
  Result := TGURL.Create(SV(Text));
end;

function FileURLToFilePath(const Url: TGURL; out Path: RawByteString): Boolean;
var
  Text: RawByteString;
  I: SizeInt;
  Code: LongInt;
  C: AnsiChar;
begin
  Path := '';
  Result := False;
  if not Url.IsValid or not Url.SchemeIsFile or (Url.Host <> '') and (Url.Host <> 'localhost') then
    Exit;
  Text := Url.Path;
  I := 1;
  while I <= Length(Text) do
  begin
    C := Text[I];
    if C = '%' then
    begin
      Code := StrToIntDef('$' + Copy(Text, I + 1, 2), -1);
      if (I + 2 <= Length(Text)) and (Code >= 0) then
      begin
        C := AnsiChar(Code);
        Inc(I, 2);
        { These cannot be in the name of a file. Taken as they are, they would lead to another one. }
        if C in ['/', #0 {$ifdef WINDOWS}, '\' {$endif}] then
        begin
          Path := '';
          Exit;
        end;
      end;
    end;
    Inc(I);
    { Two of them count as one. On Windows two at the beginning would be a server. }
    if (C = '/') and (Path <> '') and (Path[Length(Path)] = '/') then
      Continue;
    Path := Path + C;
  end;
  Result := Path <> '';
end;

end.
