{ temporal_rs.time_zone - time zones as Temporal knows them: those of the tz database and whole minutes that a clock is
  ahead of UTC. After temporal_rs 0.2.3's builtins/core/time_zone.rs and parsers/time_zone.rs, and timezone_provider
  0.2.3's zoneinfo64.rs. Copyright (c) the temporal_rs developers. Pascal version copyright (c) 2026 Andrew Christison. MIT
  licence, see licences/temporal_rs.txt. }
unit temporal_rs.time_zone;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  temporal_rs.int128, temporal_rs.options, temporal_rs.duration, temporal_rs.iso, temporal_rs.parsers, ixdtf,
  timezone_provider.normalizer, icu.timezone;

type
  { when something was, and how many nanoseconds the clocks were ahead of UTC }
  TEpochAndOffset = record
    Ns: TInt128;
    Offset: Int64;
  end;

  { when a clock showed a time: once, twice, or never as it was set in between }
  TCandidates = record
    Count: LongInt;
    Items: array[0..1] of TEpochAndOffset;
    { if never }
    OffsetBefore, OffsetAfter: Int64;
    Transition: TInt128;
  end;

  TTimeZone = record
    IsOffset: Boolean;
    { of icu.timezone }
    Zone: LongInt;
    Minutes: LongInt;
    class function Utc: TTimeZone; static;
    class function FromMinutes(Minutes: LongInt): TTimeZone; static;
    { False if there is no such one }
    class function Find(const Name: TSlice; out Zone: TTimeZone): Boolean; static;
    { of what was read. This fails if there is no such one }
    class function FromRecord(const R: TParseRecord): TTimeZone; static;
    { only a name, or an offset }
    class function FromIdentifier(Text: PAnsiChar; Length: LongInt): TTimeZone; static;
    { that, or what a date or a time says about it }
    class function FromText(Text: PAnsiChar; Length: LongInt): TTimeZone; static;
    function Identifier: ShortString;
    { It may be another name for the same zone }
    function Equals(const Other: TTimeZone): Boolean;
    { in nanoseconds }
    function OffsetAt(const Ns: TInt128): Int64;
    function DateTimeAt(const Ns: TInt128): TIsoDateTime;
    function PossibleEpochs(const Local: TIsoDateTime): TCandidates;
    function EpochOf(const Local: TIsoDateTime; Disambiguation: TDisambiguation): TEpochAndOffset;
    function Disambiguate(const Candidates: TCandidates; const Local: TIsoDateTime; Disambiguation: TDisambiguation):
      TEpochAndOffset;
    function StartOfDay(const Date: TIsoDate): TEpochAndOffset;
    { when the clocks are set the next time, or were the last time. False if they never are }
    function FindTransition(const Ns: TInt128; IsNext: Boolean; out Transition: TInt128): Boolean;
  end;

implementation

const
  kSecond = Int64(1000000000);
  kMinute = 60 * kSecond;

{ --- which it is --- }

class function TTimeZone.Utc: TTimeZone;
begin
  Result.IsOffset := False;
  Result.Minutes := 0;
  Result.Zone := FindTimeZone('UTC', False);
end;

class function TTimeZone.FromMinutes(Minutes: LongInt): TTimeZone;
begin
  Result.IsOffset := True;
  Result.Minutes := Minutes;
  Result.Zone := kNoZone;
end;

class function TTimeZone.Find(const Name: TSlice; out Zone: TTimeZone): Boolean;
var
  Buffer: array[0..63] of AnsiChar;
begin
  Zone.IsOffset := False;
  Zone.Minutes := 0;
  Zone.Zone := kNoZone;
  { no name is longer than that }
  if Name.Length <= High(Buffer) then
  begin
    Move(Name.Text^, Buffer[0], Name.Length);
    Buffer[Name.Length] := #0;
    Zone.Zone := FindTimeZone(@Buffer[0], True);
    { ICU knows it, but Temporal does not }
    if PrimaryName(Zone.Zone) = kNoName then
      Zone.Zone := kNoZone;
  end;
  Result := Zone.Zone <> kNoZone;
end;

function FromKind(Kind: TTimeZoneRecordKind; const Name: TSlice; const Offset: TOffsetRecord; out Zone: TTimeZone):
  Boolean;
begin
  { only an offset, in whole minutes }
  if Kind = TTimeZoneRecordKind.kOffset then
  begin
    Zone := TTimeZone.FromMinutes((Offset.Hour * 60 + Offset.Minute) * Offset.Sign);
    Exit(True);
  end;
  Result := TTimeZone.Find(Name, Zone);
end;

class function TTimeZone.FromRecord(const R: TParseRecord): TTimeZone;
begin
  if not FromKind(R.ZoneKind, R.ZoneName, R.ZoneOffset, Result) then
    FailRange('Unknown time zone identifier');
end;

function ReadIdentifier(Text: PAnsiChar; Length: LongInt; out Zone: TTimeZone; out Error: PAnsiChar): Boolean;
var
  Parser: TIxdtfParser;
  Kind: TTimeZoneRecordKind;
  Name: TSlice;
  Offset: TOffsetRecord;
begin
  { not a name at all }
  Error := 'Invalid TimeZone Identifier';
  Parser := TIxdtfParser.Create(Text, Length);
  if not Parser.ParseTimeZone(Kind, Name, Offset) then
    Exit(False);
  { a name, but of no zone }
  Error := 'Unknown time zone identifier';
  Result := FromKind(Kind, Name, Offset, Zone);
end;

class function TTimeZone.FromIdentifier(Text: PAnsiChar; Length: LongInt): TTimeZone;
var
  Error: PAnsiChar;
begin
  if not ReadIdentifier(Text, Length, Result, Error) then
    FailRange(Error);
end;

class function TTimeZone.FromText(Text: PAnsiChar; Length: LongInt): TTimeZone;
const
  kVariants: array[0..3] of TParseVariant = (TParseVariant.kDateTime, TParseVariant.kTime, TParseVariant.kYearMonth,
    TParseVariant.kMonthDay);
  kNotValid = 'Not a valid time zone string';
var
  Error: PAnsiChar;
  R: TParseRecord;
  I: LongInt;
begin
  { only a name or an offset }
  if ReadIdentifier(Text, Length, Result, Error) then
    Exit;
  for I := 0 to High(kVariants) do
    if ReadIxdtf(Text, Length, kVariants[I], R, Error) then
    begin
      { the zone in brackets comes first }
      if R.ZoneKind <> TTimeZoneRecordKind.kNone then
      begin
        if FromKind(R.ZoneKind, R.ZoneName, R.ZoneOffset, Result) then
          Exit;
      end
      { no brackets, but Z or an offset }
      else if R.Offset.Kind = TOffsetKind.kZ then
        Exit(Utc)
      else if R.Offset.Kind = TOffsetKind.kMinutes then
        Exit(FromMinutes((R.Offset.Hour * 60 + R.Offset.Minute) * R.Offset.Sign));
      { it could be read, but says nothing about a zone }
      Break;
    end;
  FailRange(kNotValid);
end;

function TTimeZone.Identifier: ShortString;
begin
  if IsOffset then
    Result := FormatOffset(Minutes * kMinute)
  else
    Result := TimeZoneName(Zone);
end;

function TTimeZone.Equals(const Other: TTimeZone): Boolean;
begin
  if IsOffset <> Other.IsOffset then
    Exit(False);
  { a name and an offset are never the same }
  if IsOffset then
    Result := Minutes = Other.Minutes
  else
    { two names may be the same zone }
    Result := (Zone = Other.Zone) or (PrimaryName(Zone) = PrimaryName(Other.Zone));
end;

{ --- offsets --- }

{ rounds down }
function SecondsOf(const Ns: TInt128): Int64;
begin
  Result := Ns.DivEuclid(kSecond).ToInt64;
end;

{ in seconds }
function OffsetOfZone(Zone: LongInt; Seconds: Int64): LongInt;
var
  Raw, Daylight: LongInt;
begin
  GetOffset(Zone, Seconds * 1000, Raw, Daylight);
  { the usual offset and that of summer time }
  Result := (Raw + Daylight) div 1000;
end;

function TTimeZone.OffsetAt(const Ns: TInt128): Int64;
begin
  if IsOffset then
    Result := Minutes * kMinute
  else
    Result := OffsetOfZone(Zone, SecondsOf(Ns)) * kSecond;
end;

function TTimeZone.DateTimeAt(const Ns: TInt128): TIsoDateTime;
begin
  Result := TIsoDateTime.FromEpoch(Ns, OffsetAt(Ns));
end;

function TTimeZone.PossibleEpochs(const Local: TIsoDateTime): TCandidates;

  { it must be within the limits, and there are never more than two }
  procedure Add(const Ns: TInt128; Offset: Int64);
  begin
    CheckInstant(Ns);
    if Result.Count < 2 then
    begin
      Result.Items[Result.Count].Ns := Ns;
      Result.Items[Result.Count].Offset := Offset;
      Inc(Result.Count);
    end;
  end;

const
  { No clock is further ahead or behind }
  kDay = 86400;
var
  Balanced: TIsoDateTime;
  Ns: TInt128;
  Seconds, Start, Finish, Milliseconds: Int64;
  Offset, NextOffset: LongInt;
begin
  Result.Count := 0;
  Result.OffsetBefore := 0;
  Result.OffsetAfter := 0;
  Result.Transition := 0;
  { always the same offset, so there is just one }
  if IsOffset then
  begin
    Balanced := TIsoDateTime.Balance(Local.Date.Year, Local.Date.Month, Local.Date.Day, Local.Time.Hour,
      Local.Time.Minute - Minutes, Local.Time.Second, Local.Time.Millisecond, Local.Time.Microsecond,
      Local.Time.Nanosecond);
    Balanced.Date.CheckDayRange;
    Add(Balanced.ToNanoseconds, Minutes * kMinute);
    Exit;
  end;
  { Between two times at which the clocks were set they were ahead by the same: try each. }
  Ns := Local.ToNanoseconds;
  Seconds := SecondsOf(Ns);
  Start := Seconds - kDay;
  { what it was the day before }
  Offset := OffsetOfZone(Zone, Start);
  while Start < Seconds + kDay do
  begin
    { up to when it stays like this }
    Finish := High(Int64);
    NextOffset := Offset;
    if NextTransition(Zone, Start * 1000, Milliseconds) then
    begin
      Finish := FloorDiv(Milliseconds, 1000);
      NextOffset := OffsetOfZone(Zone, Finish);
    end;
    { with this offset the time is in this part }
    if (Seconds - Offset >= Start) and (Seconds - Offset < Finish) then
      Add(Ns - Int64(Offset) * kSecond, Offset * kSecond);
    { too late for this part and too early for the next: the clocks skipped it }
    if (Finish <> High(Int64)) and (Seconds - Offset >= Finish) and (Seconds - NextOffset < Finish) then
    begin
      Result.OffsetBefore := Offset * kSecond;
      Result.OffsetAfter := NextOffset * kSecond;
      Result.Transition := TInt128(Finish) * kSecond;
    end;
    { the clocks are never set again }
    if Finish = High(Int64) then
      Break;
    Start := Finish;
    Offset := NextOffset;
  end;
end;

function TTimeZone.EpochOf(const Local: TIsoDateTime; Disambiguation: TDisambiguation): TEpochAndOffset;
begin
  Result := Disambiguate(PossibleEpochs(Local), Local, Disambiguation);
end;

function TTimeZone.Disambiguate(const Candidates: TCandidates; const Local: TIsoDateTime;
  Disambiguation: TDisambiguation): TEpochAndOffset;
const
  kAmbiguous = 'Rejecting ambiguous time zones.';
var
  Difference: TTimeDuration;
  Moved: TIsoDateTime;
  Days: Int64;
  Possible: TCandidates;
begin
  { no doubt }
  if Candidates.Count = 1 then
    Exit(Candidates.Items[0]);
  if Disambiguation = TDisambiguation.kReject then
    FailRange(kAmbiguous);
  { twice: the first, unless the later one is asked for }
  if Candidates.Count = 2 then
    Exit(Candidates.Items[Ord(Disambiguation = TDisambiguation.kLater)]);
  { as if the clocks had not been set yet, or already }
  Difference.Ns := Candidates.OffsetAfter - Candidates.OffsetBefore;
  if Disambiguation = TDisambiguation.kEarlier then
    Difference.Ns := -Difference.Ns;
  Moved.Time := Local.Time.Add(Difference, Days);
  Moved.Date := TIsoDate.TryBalance(Local.Date.Year, Local.Date.Month, Local.Date.Day + Days);
  { there it exists }
  Possible := PossibleEpochs(Moved);
  TemporalAssert(Possible.Count > 0);
  if Disambiguation = TDisambiguation.kEarlier then
    Result := Possible.Items[0]
  else
    Result := Possible.Items[Possible.Count - 1];
end;

function TTimeZone.StartOfDay(const Date: TIsoDate): TEpochAndOffset;
var
  Possible: TCandidates;
begin
  { when the clock shows midnight }
  Possible := PossibleEpochs(TIsoDateTime.Unchecked(Date, kMidnight));
  if Possible.Count > 0 then
    Exit(Possible.Items[0]);
  { midnight was skipped: the day begins when the clocks are set }
  Result.Ns := Possible.Transition;
  Result.Offset := Possible.OffsetAfter;
end;

function TTimeZone.FindTransition(const Ns: TInt128; IsNext: Boolean; out Transition: TInt128): Boolean;
var
  Seconds, Milliseconds: Int64;
begin
  Result := False;
  Transition := 0;
  { it never changes }
  if IsOffset then
    Exit;
  Seconds := SecondsOf(Ns);
  { a part of a second later than the full one, which may be a change itself }
  if not IsNext and (Ns <> TInt128(Seconds) * kSecond) then
    Inc(Seconds);
  repeat
    if IsNext then
      Result := NextTransition(Zone, Seconds * 1000, Milliseconds)
    else
      Result := PreviousTransition(Zone, Seconds * 1000, Milliseconds);
    if not Result then
      Exit;
    { the one that was found, from which it goes on }
    Seconds := FloorDiv(Milliseconds, 1000);
    { A country may have changed only the names, or what it calls summer time }
  until OffsetOfZone(Zone, Seconds - 1) <> OffsetOfZone(Zone, Seconds);
  Transition := TInt128(Seconds) * kSecond;
  { beyond the limits it does not count }
  Result := IsValidInstant(Transition);
end;

end.
