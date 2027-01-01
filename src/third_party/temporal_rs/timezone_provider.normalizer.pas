{ timezone_provider.normalizer - which names of time zones Temporal takes, and which of them are the same zone. ICU
  knows
  more names, and links some that the tz database keeps apart. After timezone_provider 0.2.3's tzdb.rs. Copyright (c) the
  temporal_rs developers. Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/temporal_rs.txt. }
unit timezone_provider.normalizer;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

const
  kNoName = -1;

{ of one of icu.timezone: the number of the name that it goes by first, or kNoName if Temporal does not know it }
function PrimaryName(Zone: LongInt): LongInt;

implementation

uses
  icu.timezone;

{$I timezone_provider.normalizer_data.inc}

const
  kMaxZones = 1024;

var
  { of icu.timezone's }
  Primaries: array[0..kMaxZones - 1] of SmallInt;
  IsReady: Boolean;

procedure Prepare;
var
  I, Zone: LongInt;
begin
  { -1 everywhere, which is kNoName }
  FillChar(Primaries, SizeOf(Primaries), $FF);
  for I := 0 to High(kNames) do
  begin
    { ICU has its own numbers for the zones }
    Zone := FindTimeZone(kNames[I], False);
    if (Zone >= 0) and (Zone < kMaxZones) then
      Primaries[Zone] := kPrimary[I];
  end;
  IsReady := True;
end;

function PrimaryName(Zone: LongInt): LongInt;
begin
  { only when it is asked for the first time }
  if not IsReady then
    Prepare;
  if (Zone < 0) or (Zone >= kMaxZones) then
    Exit(kNoName);
  Result := Primaries[Zone];
end;

end.
