{ icu.timezone - how clocks were and are set in the zones of the tz database. After olsontz.cpp, simpletz.cpp,
  timezone.cpp and tznames_impl.cpp of ICU 78.3; the tables are made by tools/timezones.py from ICU's. Copyright (c)
  1997 and later Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see
    THIRD-PARTY.md.
  What is different here: a zone is its number, and nothing has to be opened. Names of zones are in English only. }
unit icu.timezone;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$Q-}{$R-}

interface

type
  { how a time on a clock is understood that the clock never showed, or showed twice: as if the clock had not been set
    yet, or as if it had been }
  TLocalOption = (kFormer, kLatter);

const
  kMsPerDay = 86400000;
  { of ICU's data. They are in alphabetical order }
  kNoZone = -1;

{ kNoZone if there is no such one. Exact, but not in upper and lower case if IgnoreCase }
function FindTimeZone(Name: PAnsiChar; IgnoreCase: Boolean): LongInt;
function TimeZoneCount: LongInt;
function TimeZoneName(Zone: LongInt): PAnsiChar;
{ the one of which it is another name, or itself }
function LinkedTimeZone(Zone: LongInt): LongInt;
{ two letters, or two spaces if it belongs to no country }
function TimeZoneRegion(Zone: LongInt): PAnsiChar;
{ of tz, as in 2026a }
function TimeZoneVersion: PAnsiChar;

{ Time is milliseconds since 1970 began, in UTC. Raw is how far the zone is ahead, in milliseconds, and Daylight what
  summer time adds to that }
procedure GetOffset(Zone: LongInt; Time: Int64; out Raw, Daylight: LongInt);
{ Time is what the clock shows }
procedure GetOffsetFromLocal(Zone: LongInt; Time: Int64; NonExisting, Duplicated: TLocalOption; out Raw,
  Daylight: LongInt);
{ of its clocks, after Time. False if there is none }
function NextTransition(Zone: LongInt; Time: Int64; out Transition: Int64): Boolean;
{ before Time }
function PreviousTransition(Zone: LongInt; Time: Int64; out Transition: Int64): Boolean;

type
  TLongName = (kGeneric, kStandard, kDaylight);

{ in UTF-8, as in Central European Time. nil if it has none: then write how far it is ahead }
function TimeZoneLongName(Zone: LongInt; Kind: TLongName; Time: Int64): PAnsiChar;

{ --- days --- }

{ since 1970 began. Month is 0 to 11 }
function DayOfDate(Year, Month, Day: Int64): Int64;
procedure DateOfDay(Day: Int64; out Year, Month, DayOfMonth: LongInt);
function MonthLength(Year, Month: LongInt): LongInt;
{ rounds down }
function FloorDiv(A, B: Int64): Int64; inline;

implementation

type
  { where in the tables the transitions are, and the rule for the time after them }
  TZone = record
    Transitions: Word;
    Before32: Byte;
    Count32: Word;
    After32: Byte;
    Offsets, Types: Word;
    Rule: ShortInt;
    { seconds }
    FinalOffset: LongInt;
    FinalYear: Word;
  end;
  { month, day, day of the week, seconds, mode: of the beginning and of the end of summer time; and what it adds }
  TZoneRule = array[0..10] of LongInt;
  { which name a zone had, and when }
  TMetazoneUse = record
    Metazone: Byte;
    Start, Stop: LongInt;
  end;

const
{$I icu.timezone_data.inc}
  { seconds }
  kMaxOffset = 86400;

  { what the times of a rule are }
  kWallTime = 0;
  kUtcTime = 2;

function FloorDiv(A, B: Int64): Int64;
begin
  Result := A div B;
  { div rounds towards 0 }
  if (A < 0) and (Result * B <> A) then
    Dec(Result);
end;

function DayOfDate(Year, Month, Day: Int64): Int64;
var
  Era, DayOfYear: Int64;
begin
  { months beyond the year }
  Year := Year + FloorDiv(Month, 12);
  Month := Month - FloorDiv(Month, 12) * 12;
  { of years that begin in March }
  if Month < 2 then
    Dec(Year);
  Month := (Month + 10) mod 12;
  { 400 years always have the same number of days }
  Era := FloorDiv(Year, 400);
  Year := Year - Era * 400;
  { how many days the months before have }
  DayOfYear := (153 * Month + 2) div 5 + Day - 1;
  { to the days since 1970 }
  Result := Era * 146097 + Year * 365 + Year div 4 - Year div 100 + DayOfYear - 719468;
end;

procedure DateOfDay(Day: Int64; out Year, Month, DayOfMonth: LongInt);
var
  Era: Int64;
  D, Y, M: LongInt;
begin
  Day := Day + 719468;
  Era := FloorDiv(Day, 146097);
  D := Day - Era * 146097;
  { which year of the 400 it is }
  Y := (D - D div 1460 + D div 36524 - D div 146096) div 365;
  D := D - (365 * Y + Y div 4 - Y div 100);
  { the month and the day from the day of the year }
  M := (5 * D + 2) div 153;
  DayOfMonth := D - (153 * M + 2) div 5 + 1;
  Month := (M + 2) mod 12;
  Year := Era * 400 + Y;
  if Month < 2 then
    Inc(Year);
end;

function MonthLength(Year, Month: LongInt): LongInt;
begin
  if Month = 1 then
  begin
    { February }
    Result := 28;
    if (Year and 3 = 0) and ((Year mod 100 <> 0) or (Year mod 400 = 0)) then
      Result := 29;
  end
  else
    { 31 and 30 by turns, and two of 31 in July and August }
    Result := 30 + (Month + Ord(Month < 7) and 1) and 1;
end;

{ --- by name --- }

function Lower(C: AnsiChar): AnsiChar; inline;
begin
  Result := C;
  if C in ['A'..'Z'] then
    Result := AnsiChar(Ord(C) + 32);
end;

function SameName(A, B: PAnsiChar; IgnoreCase: Boolean): Boolean;
begin
  { as long as both are the same }
  while (A^ <> #0) and ((A^ = B^) or IgnoreCase and (Lower(A^) = Lower(B^))) do
  begin
    Inc(A);
    Inc(B);
  end;
  Result := A^ = B^;
end;

function FindTimeZone(Name: PAnsiChar; IgnoreCase: Boolean): LongInt;
begin
  { one after the other }
  for Result := 0 to kZoneCount - 1 do
    if SameName(kZoneNames[Result], Name, IgnoreCase) then
      Exit;
  Result := kNoZone;
end;

function TimeZoneCount: LongInt;
begin
  Result := kZoneCount;
end;

function TimeZoneName(Zone: LongInt): PAnsiChar;
begin
  Result := kZoneNames[Zone];
end;

function LinkedTimeZone(Zone: LongInt): LongInt;
begin
  Result := kZoneLinks[Zone];
end;

function TimeZoneRegion(Zone: LongInt): PAnsiChar;
begin
  Result := kZoneRegions + 2 * Zone;
end;

function TimeZoneVersion: PAnsiChar;
begin
  Result := kTimeZoneVersion;
end;

{ --- the rules that hold from some year on --- }

{ 1 if the date is after that of the rule, -1 if it is before it, 0 if it is the same. DayOfWeek is 1 to 7 }
function CompareToRule(Year, Month, Day, DayOfWeek, Millis, Delta: LongInt; Rule: PLongInt): LongInt;
var
  Length, RuleDay, RuleWeekday: LongInt;
begin
  Length := MonthLength(Year, Month);
  { the clock of the rule may be on another day }
  Millis := Millis + Delta;
  while Millis >= kMsPerDay do
  begin
    Dec(Millis, kMsPerDay);
    Inc(Day);
    DayOfWeek := 1 + DayOfWeek mod 7;
    if Day > Length then
    begin
      Day := 1;
      Inc(Month);
    end;
  end;
  while Millis < 0 do
  begin
    Inc(Millis, kMsPerDay);
    Dec(Day);
    { the day before }
    DayOfWeek := 1 + (DayOfWeek + 5) mod 7;
    if Day < 1 then
    begin
      if Month = 0 then
        Day := 31
      else
        Day := MonthLength(Year, Month - 1);
      Dec(Month);
    end;
  end;
  { another month: that is enough }
  if Month <> Rule[0] then
    Exit(1 - 2 * Ord(Month < Rule[0]));
  RuleDay := Rule[1];
  RuleWeekday := Rule[2];
  if RuleWeekday > 0 then
  begin
    { the first, second... one of the month, or if it is negative, from its end }
    if RuleDay > 0 then
      RuleDay := 1 + (RuleDay - 1) * 7 + (7 + RuleWeekday - (DayOfWeek - Day + 1)) mod 7
    else
      RuleDay := Length + (RuleDay + 1) * 7 - (7 + (DayOfWeek + Length - Day) - RuleWeekday) mod 7;
  end
  else if RuleWeekday < 0 then
  begin
    RuleWeekday := -RuleWeekday;
    { on that day or after it, or if it is negative, before it }
    if RuleDay > 0 then
      RuleDay := RuleDay + (49 + RuleWeekday - RuleDay - DayOfWeek + Day) mod 7
    else
    begin
      RuleDay := -RuleDay;
      RuleDay := RuleDay - (49 - RuleWeekday + RuleDay + DayOfWeek - Day) mod 7;
    end;
  end;
  { another day, or the time of the day }
  if Day <> RuleDay then
    Exit(1 - 2 * Ord(Day < RuleDay));
  Result := Ord(Millis > Rule[3] * 1000) - Ord(Millis < Rule[3] * 1000);
end;

{ what summer time adds when clocks without it show Time }
function DaylightByRule(const Rule: TZoneRule; Raw: LongInt; Time: Int64): LongInt;
var
  Days: Int64;
  Year, Month, Day, DayOfWeek, Millis, Start, Stop, Delta: LongInt;
  IsSouthern: Boolean;
begin
  { the date on the clock }
  Days := FloorDiv(Time, kMsPerDay);
  Millis := Time - Days * kMsPerDay;
  DateOfDay(Days, Year, Month, Day);
  { the first day of 1970 was a Thursday }
  DayOfWeek := (Days + 4) - FloorDiv(Days + 4, 7) * 7 + 1;
  { the summer goes over the end of the year }
  IsSouthern := Rule[0] > Rule[5];
  Delta := 0;
  if Rule[4] = kUtcTime then
    Delta := -Raw;
  { is it after the beginning of summer time? }
  Start := CompareToRule(Year, Month, Day, DayOfWeek, Millis, Delta, @Rule[0]);
  Stop := 0;
  { only if the end can still make a difference }
  if IsSouthern <> (Start >= 0) then
  begin
    Delta := 0;
    if Rule[9] = kUtcTime then
      Delta := -Raw
    else if Rule[9] = kWallTime then
      Delta := Rule[10] * 1000;
    Stop := CompareToRule(Year, Month, Day, DayOfWeek, Millis, Delta, @Rule[5]);
  end;
  Result := 0;
  { between the beginning and the end, or in the south, not between them }
  if not IsSouthern and (Start >= 0) and (Stop < 0) or IsSouthern and ((Start >= 0) or (Stop < 0)) then
    Result := Rule[10] * 1000;
end;

{ --- the transitions of the past --- }

function TransitionCount(const Z: TZone): LongInt; inline;
begin
  Result := Z.Before32 + Z.Count32 + Z.After32;
end;

{ seconds }
function TransitionTime(const Z: TZone; Index: LongInt): Int64;
var
  P: PLongInt;
begin
  { old ones take 64 bits, then come those of 32, and new ones have 64 again }
  P := @kTransitions[Z.Transitions];
  if Index < Z.Before32 then
    Exit(Int64(P[2 * Index]) shl 32 or LongWord(P[2 * Index + 1]));
  Inc(P, 2 * Z.Before32);
  Dec(Index, Z.Before32);
  if Index < Z.Count32 then
    Exit(P[Index]);
  Inc(P, Z.Count32);
  Dec(Index, Z.Count32);
  Result := Int64(P[2 * Index]) shl 32 or LongWord(P[2 * Index + 1]);
end;

{ two numbers: what holds after a transition, or if Index is -1, before the first one }
function OffsetsAfter(const Z: TZone; Index: LongInt): PLongInt; inline;
begin
  Result := @kTypeOffsets[Z.Offsets];
  if Index >= 0 then
    Inc(Result, 2 * kTransitionTypes[Z.Types + Index]);
end;

function UsesRule(const Z: TZone; Time: Int64): Boolean; inline;
begin
  Result := (Z.Rule >= 0) and (Time >= DayOfDate(Z.FinalYear, 0, 1) * kMsPerDay);
end;

procedure GetOffset(Zone: LongInt; Time: Int64; out Raw, Daylight: LongInt);
var
  Z: ^TZone;
  Seconds: Int64;
  Low_, High_, Middle: LongInt;
  P: PLongInt;
begin
  Z := @kZones[kZoneLinks[Zone]];
  { the years after the last transition }
  if UsesRule(Z^, Time) then
  begin
    Raw := Z.FinalOffset * 1000;
    Daylight := DaylightByRule(kRules[Z.Rule], Raw, Time + Raw);
    Exit;
  end;
  Seconds := FloorDiv(Time, 1000);
  { the last that is not later }
  Low_ := -1;
  High_ := TransitionCount(Z^) - 1;
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_ + 1) div 2;
    if TransitionTime(Z^, Middle) <= Seconds then
      Low_ := Middle
    else
      High_ := Middle - 1;
  end;
  P := OffsetsAfter(Z^, Low_);
  Raw := P[0] * 1000;
  Daylight := P[1] * 1000;
end;

procedure GetOffsetFromLocal(Zone: LongInt; Time: Int64; NonExisting, Duplicated: TLocalOption; out Raw,
  Daylight: LongInt);
var
  Z: ^TZone;
  Seconds, Transition: Int64;
  Index, Before, After: LongInt;
  UsesBefore: Boolean;
  P: PLongInt;
begin
  Z := @kZones[kZoneLinks[Zone]];
  { the years after the last transition }
  if UsesRule(Z^, Time) then
  begin
    Raw := Z.FinalOffset * 1000;
    Daylight := DaylightByRule(kRules[Z.Rule], Raw, Time);
    { near a transition, the clock as it was before }
    if (Daylight > 0) and (NonExisting = TLocalOption.kFormer) or (Daylight = 0) and (Duplicated =
      TLocalOption.kFormer) then
      Daylight := DaylightByRule(kRules[Z.Rule], Raw, Time - kRules[Z.Rule][10] * 1000);
    Exit;
  end;
  Seconds := FloorDiv(Time, 1000);
  Index := TransitionCount(Z^) - 1;
  { from the last one back }
  while Index >= 0 do
  begin
    Transition := TransitionTime(Z^, Index);
    { it can only be this one if it is less than a day away }
    if Seconds >= Transition - kMaxOffset then
    begin
      P := OffsetsAfter(Z^, Index - 1);
      Before := P[0] + P[1];
      P := OffsetsAfter(Z^, Index);
      After := P[0] + P[1];
      { by which it is known what the clock shows then }
      if After >= Before then
        UsesBefore := NonExisting = TLocalOption.kLatter
      else
        { the clock goes back: a time comes twice }
        UsesBefore := Duplicated = TLocalOption.kFormer;
      if UsesBefore then
        Inc(Transition, Before)
      else
        Inc(Transition, After);
    end;
    if Seconds >= Transition then
      Break;
    Dec(Index);
  end;
  P := OffsetsAfter(Z^, Index);
  Raw := P[0] * 1000;
  Daylight := P[1] * 1000;
end;

{ of the rules, when summer time begins or ends in a year }
function RuleTransition(const Z: TZone; Year: LongInt; IsStart: Boolean): Int64;
var
  Rule: PLongInt;
  Day, Weekday, First: LongInt;
begin
  { the numbers for the beginning or for the end }
  Rule := @kRules[Z.Rule][5 * Ord(not IsStart)];
  Day := Rule[1];
  Weekday := Rule[2];
  if Weekday > 0 then
  begin
    { the first, second or later one: from which day on it is looked for }
    if Day > 0 then
    begin
      Day := 1 + (Day - 1) * 7;
      Weekday := -Weekday;
    end
    else
    begin
      Day := MonthLength(Year, Rule[0]) + (Day + 1) * 7 - 6;
      Weekday := -Weekday;
    end;
  end
  else if (Weekday < 0) and (Day < 0) then
    Day := -Day - 6;
  Result := DayOfDate(Year, Rule[0], Day);
  if Weekday < 0 then
  begin
    { from there on, the first of these }
    First := (Result + 4) - FloorDiv(Result + 4, 7) * 7 + 1;
    Result := Result + (-Weekday - First + 7) mod 7;
  end;
  Result := Result * kMsPerDay + Int64(Rule[3]) * 1000;
  { from the time on the clock to UTC }
  if Rule[4] <> kUtcTime then
    Dec(Result, Int64(Z.FinalOffset) * 1000);
  if (Rule[4] = kWallTime) and not IsStart then
    Dec(Result, kRules[Z.Rule][10] * 1000);
end;

{ whether anything changes }
function IsRealTransition(Zone: LongInt; Time: Int64): Boolean;
var
  Raw, Daylight, OldRaw, OldDaylight: LongInt;
begin
  { at that time, and just before it }
  GetOffset(Zone, Time, Raw, Daylight);
  GetOffset(Zone, Time - 1, OldRaw, OldDaylight);
  Result := Raw + Daylight <> OldRaw + OldDaylight;
end;

function NextTransition(Zone: LongInt; Time: Int64; out Transition: Int64): Boolean;
var
  Z: ^TZone;
  Index, Year, Month, Day: LongInt;
  A, B: Int64;
begin
  Z := @kZones[kZoneLinks[Zone]];
  Transition := 0;
  Result := True;
  { those of the past: the first that is later }
  for Index := 0 to TransitionCount(Z^) - 1 do
  begin
    Transition := TransitionTime(Z^, Index) * 1000;
    if (Transition > Time) and not UsesRule(Z^, Transition) and IsRealTransition(Zone, Transition) then
      Exit;
  end;
  { no rule, so there will be no more }
  if Z.Rule < 0 then
    Exit(False);
  { from the year before on, by the rule }
  DateOfDay(FloorDiv(Time, kMsPerDay), Year, Month, Day);
  if Year < Z.FinalYear then
    Year := Z.FinalYear;
  Dec(Year);
  repeat
    A := RuleTransition(Z^, Year, True);
    B := RuleTransition(Z^, Year, False);
    { in the south the end comes first in the year }
    if A > B then
    begin
      Transition := A;
      A := B;
      B := Transition;
    end;
    { the first of the two that is later }
    if (A > Time) and UsesRule(Z^, A) then
      Transition := A
    else
      Transition := B;
    Inc(Year);
  until (Transition > Time) and UsesRule(Z^, Transition);
end;

function PreviousTransition(Zone: LongInt; Time: Int64; out Transition: Int64): Boolean;
var
  Z: ^TZone;
  Index, Year, Month, Day: LongInt;
  A, B: Int64;
begin
  Z := @kZones[kZoneLinks[Zone]];
  Result := True;
  { after the last one of the past the rule comes first }
  if UsesRule(Z^, Time - 1) then
  begin
    DateOfDay(FloorDiv(Time, kMsPerDay), Year, Month, Day);
    Inc(Year);
    repeat
      A := RuleTransition(Z^, Year, True);
      B := RuleTransition(Z^, Year, False);
      if A < B then
      begin
        Transition := A;
        A := B;
        B := Transition;
      end;
      Transition := B;
      if A < Time then
        Transition := A;
      Dec(Year);
    until Transition < Time;
    if UsesRule(Z^, Transition) then
      Exit;
  end;
  { those of the past, from the last one back }
  for Index := TransitionCount(Z^) - 1 downto 0 do
  begin
    Transition := TransitionTime(Z^, Index) * 1000;
    if (Transition < Time) and not UsesRule(Z^, Transition) and IsRealTransition(Zone, Transition) then
      Exit;
  end;
  Transition := 0;
  Result := False;
end;

{ --- what they are called --- }

function TimeZoneLongName(Zone: LongInt; Kind: TLongName; Time: Int64): PAnsiChar;
var
  Key, Index: LongInt;
begin
  Result := nil;
  { it has no name }
  Key := LongInt(kZoneKeys[Zone]) - 1;
  if Key < 0 then
    Exit;
  { a name of its own, which few zones have }
  if kOwnNames[Key] > 0 then
    Result := kLongNames[3 * kOwnNames[Key] + Ord(Kind)];
  if Result <> nil then
    Exit;
  Time := FloorDiv(Time, 60000);
  { the name of the group that the zone was in at that time }
  for Index := kFirstMetazoneUse[Key] to LongInt(kFirstMetazoneUse[Key + 1]) - 1 do
    if (Time >= kMetazoneUses[Index].Start) and ((Time < kMetazoneUses[Index].Stop) or
      (kMetazoneUses[Index].Stop = High(LongInt))) then
      Exit(kLongNames[3 * kMetazoneUses[Index].Metazone + Ord(Kind)]);
end;

end.
