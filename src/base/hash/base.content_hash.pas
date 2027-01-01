{ base.content_hash - a number that stands for the content of something, so that it is known whether it is still the same
  without keeping all of it. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Whatever can be part of a picture adds itself to one of these. If two pictures end with the same number they look the
  same. Something that cannot say what it consists of calls Unknown, and then
    the number is one that never comes again. }
unit base.content_hash;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

type
  TContentHash = record
  private
    FValue: QWord;
  public
    class function Start: TContentHash; static;
    procedure Add(Value: QWord); inline;
    { bit by bit, so 0 and -0 are not the same }
    procedure AddSingle(Value: Single); inline;
    { in memory; Size is in bytes. Nothing that is a pointer, or the gaps in a record }
    procedure AddBytes(Data: Pointer; Size: SizeInt);
    procedure Unknown;
    property Value: QWord read FValue;
  end;

implementation

var
  LastUnknown: QWord;

class function TContentHash.Start: TContentHash;
begin
  Result.FValue := QWord($9E3779B97F4A7C15);
end;

{ Multiplying brings what is in the lower bits up, and the shift brings it down again. }
procedure TContentHash.Add(Value: QWord);
begin
  FValue := (FValue xor Value) * QWord($FF51AFD7ED558CCD);
  FValue := FValue xor (FValue shr 32);
end;

procedure TContentHash.AddSingle(Value: Single);
begin
  Add(QWord(PLongWord(@Value)^));
end;

procedure TContentHash.AddBytes(Data: Pointer; Size: SizeInt);
var
  Rest: QWord;
begin
  { the size too, or "a" and "a" with a zero behind it would be the same }
  Add(QWord(Size));
  while Size >= 8 do
  begin
    Add(Unaligned(PQWord(Data)^));
    Inc(PByte(Data), 8);
    Dec(Size, 8);
  end;
  if Size = 0 then Exit;
  Rest := 0;
  Move(Data^, Rest, Size);
  Add(Rest);
end;

procedure TContentHash.Unknown;
begin
  Inc(LastUnknown);
  Add(LastUnknown);
  Add(QWord($C2B2AE3D27D4EB4F));
end;

end.
