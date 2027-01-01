{ blink.network_utils - reading data: addresses. After Chromium 150's
  third_party/blink/renderer/platform/network/network_utils.* and net/base/data_url.cc. Copyright 2016 and 2012 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.network_utils;
{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses SysUtils, url.gurl;

{ what a data: address holds. False if it is not well formed, or empty }
function ReadDataUrl(const Url: TGURL; out Data: TBytes): Boolean;

implementation

uses base.base64, base.strings.string_view;

{ The contents of an address that begins with "data:". False if it has no comma, is empty or is broken. }
function ReadDataUrl(const Url: TGURL; out Data: TBytes): Boolean;
var Text, Bytes: RawByteString; Comma, I, Count: LongInt; IsBase64: Boolean;

  function Digit(C: AnsiChar): LongInt;
  begin
    case C of
      '0'..'9': Result := Ord(C) - Ord('0');
      'A'..'F': Result := Ord(C) - Ord('A') + 10;
      'a'..'f': Result := Ord(C) - Ord('a') + 10;
      else Result := -1;
    end;
  end;

begin
  Data := nil;
  Text := Url.GetContent;
  Comma := Pos(',', Text);
  if Comma = 0 then Exit(False);
  IsBase64 := Pos(';base64,', LowerCase(Copy(Text, 1, Comma))) > 0;
  Delete(Text, 1, Comma);
  SetLength(Bytes, Length(Text));
  I := 1;
  Count := 0;
  { A percent sign without two digits after it is just a percent sign. }
  while I <= Length(Text) do
  begin
    Inc(Count);
    if (Text[I] = '%') and (I + 2 <= Length(Text)) and (Digit(Text[I + 1]) >= 0) and (Digit(Text[I + 2]) >= 0) then
    begin
      Bytes[Count] := AnsiChar(Digit(Text[I + 1]) * 16 + Digit(Text[I + 2]));
      Inc(I, 3);
    end
    else
    begin
      Bytes[Count] := Text[I];
      Inc(I);
    end;
  end;
  SetLength(Bytes, Count);
  if IsBase64 and not Base64Decode(SV(Bytes), Bytes, TBase64DecodePolicy.kForgiving) then Exit(False);
  Result := Bytes <> '';
  if not Result then Exit;
  SetLength(Data, Length(Bytes));
  Move(Bytes[1], Data[0], Length(Bytes));
end;

end.
