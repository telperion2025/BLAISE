{ icu.uniset - the sets of characters and strings that have names in Unicode: general categories, scripts and what is
  true or not for a character. After uniset.h and uchar.h of ICU 78.3; the tables are made by tools/icutables.pas and
  are not ICU's own. Copyright (c) 1991 and later Unicode, Inc.; Pascal version copyright (c) 2026 Andrew Christison.
  Unicode licence, see THIRD-PARTY.md. }
unit icu.uniset;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.utf_string_conversion_utils;

type
  TCodePointRange = record
    First, Last: UChar32;
  end;
  { in order, and not one next to the other }
  TCodePointRanges = array of TCodePointRange;
  TCodePoints = array of UChar32;

{ Names are exact, short or long. A general category is gc=Lu, a script sc=Latn or scx=Latn if all characters are meant
  that it uses. The result is -1 if there is no such set, or if it is empty }
function FindNamedSet(const Name: RawByteString): LongInt;
procedure ReadNamedSet(Index: LongInt; out Ranges: TCodePointRanges; out Strings: TArray<TCodePoints>);

implementation

const
{$I icu.uniset_data.inc}

function FindNamedSet(const Name: RawByteString): LongInt;
var P: PAnsiChar; I: SizeInt;
begin
  if Name <> '' then
    for Result := 0 to High(kSetNames) do
    begin
      { all names of one set, with commas between them }
      P := kSetNames[Result];
      repeat
        I := 1;
        while (I <= Length(Name)) and (P^ = Name[I]) do
        begin
          Inc(P);
          Inc(I);
        end;
        { the whole name, and nothing behind it }
        if (I > Length(Name)) and (P^ in [#0, ',']) then Exit;
        { on to the next name }
        while not (P^ in [#0, ',']) do Inc(P);
        if P^ = #0 then Break;
        Inc(P);
      until False;
    end;
  Result := -1;
end;

procedure ReadNamedSet(Index: LongInt; out Ranges: TCodePointRanges; out Strings: TArray<TCodePoints>);
var P, I, J, Position: LongInt;

  function Number: LongInt;
  var Shift: LongInt;
  begin
    Result := 0;
    Shift := 0;
    { seven bits at a time, the lowest first; the last byte is below 128 }
    while kSetBytes[P] > 127 do
    begin
      Result := Result or (kSetBytes[P] and 127) shl Shift;
      Inc(P);
      Inc(Shift, 7);
    end;
    Result := Result or kSetBytes[P] shl Shift;
    Inc(P);
  end;

begin
  P := kSetStarts[Index];
  Ranges := nil;
  Strings := nil;
  { how many ranges and strings there are }
  SetLength(Ranges, Number);
  SetLength(Strings, Number);
  Position := 0;
  for I := 0 to High(Ranges) do
  begin
    { each number is the distance from the one before }
    Ranges[I].First := Position + Number;
    Ranges[I].Last := Ranges[I].First + Number;
    Position := Ranges[I].Last + 1;
  end;
  for I := 0 to High(Strings) do
  begin
    SetLength(Strings[I], Number);
    for J := 0 to High(Strings[I]) do Strings[I][J] := Number;
  end;
end;

end.
