{ temporal_rs.relative - durations that are rounded or written as a number of one unit, for which it matters when they
  begin: months, and days on which the clocks are set, differ in length. After temporal_rs 0.2.3's
  builtins/core/duration/normalized.rs and the diff of iso.rs. With what Chromium
  corrected, which became 0.2.4. Copyright (c) the temporal_rs developers. Pascal version
  copyright (c) 2026 Andrew Christison. MIT licence, see licences/temporal_rs.txt. }
unit temporal_rs.relative;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  temporal_rs.int128, temporal_rs.options, temporal_rs.duration, temporal_rs.iso, temporal_rs.calendar,
  temporal_rs.time_zone, icu_calendar;

type
  { when a duration begins. Without a zone all days have 24 hours }
  TOrigin = record
    DateTime: TIsoDateTime;
    Calendar: TCalendarKind;
    HasZone: Boolean;
    Zone: TTimeZone;
    { of this origin }
    Ns: TInt128;
    { the same clock time on another date }
    function EpochOf(const Date: TIsoDate): TInt128;
  end;

{ DestinationNs is Duration after the origin }
function RoundRelativeDuration(const Duration: TInternalDuration; const Origin: TOrigin; const DestinationNs: TInt128;
  const Options: TRoundingOptions): TInternalDuration;
function TotalRelativeDuration(const Duration: TInternalDuration; const Origin: TOrigin; const DestinationNs: TInt128;
  Unit_: TUnit): Double;

{ from one to the other, both without a zone }
function DateTimeDifference(const One, Two: TIsoDateTime; Calendar: TCalendarKind; LargestUnit: TUnit):
  TInternalDuration;

implementation

type
  { the two durations between which it is, each a multiple of the increment, and when they end }
  TWindow = record
    R1, R2: Int64;
    StartNs, EndNs: TInt128;
    StartDuration, EndDuration: TDateDuration;
  end;

  TNudge = record
    Duration: TInternalDuration;
    Ns: TInt128;
    IsExpanded: Boolean;
  end;

function TOrigin.EpochOf(const Date: TIsoDate): TInt128;
var
  Local: TIsoDateTime;
begin
  { the time on the clock stays the same }
  Local := TIsoDateTime.Unchecked(Date, DateTime.Time);
  if HasZone then
    Result := Zone.EpochOf(Local, TDisambiguation.kCompatible).Ns
  else
    Result := Local.ToNanoseconds;
end;

{ -1 or 1 }
function SignOf(const Duration: TInternalDuration): LongInt;
begin
  Result := 1;
  if Duration.Sign < 0 then
    Result := -1;
end;

function TruncateTo(Value, Increment: Int64): Int64;
begin
  { down to a multiple of it, towards 0 }
  Result := Value - Value mod Increment;
end;

function ComputeWindow(const Duration: TInternalDuration; Sign: LongInt; const Origin: TOrigin;
  const Options: TRoundingOptions; IsShifted: Boolean): TWindow;
var
  D: TDateDuration;
  Step, Weeks: Int64;
  Start, Finish: TIsoDate;
begin
  D := Duration.Date;
  { one step in the direction of the duration }
  Step := Int64(Options.Increment) * Sign;
  case Options.SmallestUnit of
    TUnit.kYear:
      begin
        { whole years, and one step more }
        Result.R1 := TruncateTo(D.Years, Options.Increment);
        if IsShifted then
          Inc(Result.R1, Step);
        Result.R2 := Result.R1 + Step;
        Result.StartDuration := TDateDuration.Create(Result.R1, 0, 0, 0);
        Result.EndDuration := TDateDuration.Create(Result.R2, 0, 0, 0);
      end;
    TUnit.kMonth:
      begin
        { the years stay, and the months are rounded }
        Result.R1 := TruncateTo(D.Months, Options.Increment);
        if IsShifted then
          Inc(Result.R1, Step);
        Result.R2 := Result.R1 + Step;
        Result.StartDuration := TDateDuration.Create(D.Years, Result.R1, 0, 0);
        Result.EndDuration := TDateDuration.Create(D.Years, Result.R2, 0, 0);
      end;
    TUnit.kWeek:
      begin
        { the days are put into weeks too }
        with Origin.DateTime.Date do
        begin
          { from the date after the years and months to the one with the days }
          Start := TIsoDate.TryBalance(LongInt(Year + D.Years), LongInt(Month + D.Months), Day);
          Finish := TIsoDate.TryBalance(LongInt(Year + D.Years), LongInt(Month + D.Months), Day + D.Days);
        end;
        Start.CheckWithinLimits;
        Finish.CheckWithinLimits;
        Weeks := D.Weeks + DateUntil(Origin.Calendar, Start, Finish, TUnit.kWeek).Weeks;
        Result.R1 := TruncateTo(Weeks, Options.Increment);
        Result.R2 := Result.R1 + Step;
        Result.StartDuration := TDateDuration.Create(D.Years, D.Months, Result.R1, 0);
        Result.EndDuration := TDateDuration.Create(D.Years, D.Months, Result.R2, 0);
      end;
  else
    TemporalAssert(Options.SmallestUnit = TUnit.kDay);
    { only the days are rounded }
    Result.R1 := TruncateTo(D.Days, Options.Increment);
    Result.R2 := Result.R1 + Step;
    Result.StartDuration := TDateDuration.Create(D.Years, D.Months, D.Weeks, Result.R1);
    Result.EndDuration := TDateDuration.Create(D.Years, D.Months, D.Weeks, Result.R2);
  end;
  TemporalAssert(Result.R1 * Sign >= 0);
  { when both of them end }
  if Result.StartDuration.Sign = 0 then
    Result.StartNs := Origin.Ns
  else
    Result.StartNs := Origin.EpochOf(DateAdd(Origin.Calendar, Origin.DateTime.Date, Result.StartDuration,
      TOverflow.kConstrain));
  Result.EndNs := Origin.EpochOf(DateAdd(Origin.Calendar, Origin.DateTime.Date, Result.EndDuration,
    TOverflow.kConstrain));
end;

function IsInWindow(const Window: TWindow; const Ns: TInt128; Sign: LongInt): Boolean;
begin
  { back in time the end comes first }
  if Sign > 0 then
    Result := (Window.StartNs <= Ns) and (Ns <= Window.EndNs)
  else
    Result := (Window.EndNs <= Ns) and (Ns <= Window.StartNs);
end;

{ IsExpanded if it had to be moved by one increment: as in one month after the 31st of January }
function FindWindow(const Duration: TInternalDuration; Sign: LongInt; const Origin: TOrigin;
  const DestinationNs: TInt128; const Options: TRoundingOptions; out IsExpanded: Boolean): TWindow;
begin
  { it should be between these two, but may have to go one step on }
  Result := ComputeWindow(Duration, Sign, Origin, Options, False);
  IsExpanded := not IsInWindow(Result, DestinationNs, Sign);
  if IsExpanded then
  begin
    Result := ComputeWindow(Duration, Sign, Origin, Options, True);
    TemporalAssert(IsInWindow(Result, DestinationNs, Sign));
  end;
  TemporalAssert(Result.StartNs <> Result.EndNs);
end;

{ of units that differ in length }
function NudgeCalendarUnit(const Duration: TInternalDuration; Sign: LongInt; const Origin: TOrigin;
  const DestinationNs: TInt128; const Options: TRoundingOptions): TNudge;
var
  Window: TWindow;
  IsExpanded: Boolean;
  Divisor, Total, Rounded: TInt128;
begin
  Window := FindWindow(Duration, Sign, Origin, DestinationNs, Options, IsExpanded);
  { how long the step is at this place }
  Divisor := Window.EndNs - Window.StartNs;
  { times the divisor }
  Total := TInt128(Window.R1) * Divisor + (DestinationNs - Window.StartNs) * (Int64(Options.Increment) * Sign);
  { it is just at the end }
  if Total = TInt128(Window.R2) * Divisor then
    Rounded := Abs(Window.R2)
  else
    Rounded := ApplyRounding(UnsignedRoundingMode(Options.RoundingMode, Sign > 0), Total.Abs, Divisor.Abs,
      Abs(Window.R1), Abs(Window.R2));
  { it became the longer one }
  if Rounded = TInt128(Abs(Window.R2)) then
  begin
    Result.Duration := TInternalDuration.FromDate(Window.EndDuration);
    Result.Ns := Window.EndNs;
    Result.IsExpanded := True;
  end
  else
  begin
    Result.Duration := TInternalDuration.FromDate(Window.StartDuration);
    Result.Ns := Window.StartNs;
    Result.IsExpanded := IsExpanded;
  end;
end;

{ of hours and less, where a day may have 23 or 25 hours }
function NudgeToZonedTime(const Duration: TInternalDuration; Sign: LongInt; const Origin: TOrigin;
  const Options: TRoundingOptions): TNudge;
var
  Start, Finish: TIsoDate;
  StartNs, EndNs: TInt128;
  DaySpan, Rounded, Beyond: TTimeDuration;
  D: TDateDuration;
begin
  D := Duration.Date;
  { the day on which the time begins, and the next }
  Start := DateAdd(Origin.Calendar, Origin.DateTime.Date, D, TOverflow.kConstrain);
  Finish := TIsoDate.Balance(Start.Year, Start.Month, Start.Day + Sign);
  StartNs := Origin.EpochOf(Start);
  EndNs := Origin.EpochOf(Finish);
  { how long this day is }
  DaySpan := TTimeDuration.Difference(EndNs, StartNs);
  { only the time is rounded }
  Rounded := Duration.Time.Round(Options.Length, Options.RoundingMode);
  { how much it is longer than the day }
  Beyond := Rounded.Add(-DaySpan.Ns);
  Result.IsExpanded := Beyond.Sign <> -Sign;
  if Result.IsExpanded then
  begin
    { It reaches into the next day. }
    Rounded := Beyond.Round(Options.Length, Options.RoundingMode);
    Result.Ns := Rounded.Ns + EndNs;
    Inc(D.Days, Sign);
  end
  else
    Result.Ns := Rounded.Ns + StartNs;
  Result.Duration := TInternalDuration.Create(TDateDuration.Create(D.Years, D.Months, D.Weeks, D.Days), Rounded);
end;

{ of units that never differ in length }
function NudgeToDayOrTime(const Duration: TInternalDuration; const DestinationNs: TInt128;
  const Options: TRoundingOptions): TNudge;
var
  Time, Rounded, Rest: TTimeDuration;
  Whole, RoundedWhole, Days: Int64;
  Delta: LongInt;
begin
  { days and time together }
  Time := Duration.Time.AddDays(Duration.Date.Days);
  Rounded := Time.Round(Options.Length, Options.RoundingMode);
  { how many whole days it was, and how many it is now }
  Whole := (Time.Ns div kNsPerDay).ToInt64;
  RoundedWhole := (Rounded.Ns div kNsPerDay).ToInt64;
  { has it reached another day? }
  Delta := Ord(RoundedWhole > Whole) - Ord(RoundedWhole < Whole);
  Result.IsExpanded := Delta = Time.Sign;
  { the end moves by as much as it was rounded }
  Result.Ns := Rounded.Ns - Time.Ns + DestinationNs;
  Days := 0;
  Rest := Rounded;
  { days again, if they were asked for }
  if IsDateUnit(Options.LargestUnit) then
  begin
    Days := RoundedWhole;
    Rest := Rounded.AddDays(-RoundedWhole);
  end;
  Result.Duration := TInternalDuration.Combine(TDateDuration.Create(Duration.Date.Years, Duration.Date.Months,
    Duration.Date.Weeks, Days), Rest);
end;

{ Rounding up may have made a whole month, week or year: then it is counted as one. }
function BubbleRelativeDuration(const Duration: TInternalDuration; Sign: LongInt; const Ns: TInt128;
  const Origin: TOrigin; LargestUnit, SmallestUnit: TUnit): TInternalDuration;
var
  Unit_: TUnit;
  D, Longer: TDateDuration;
  Beyond: TInt128;
begin
  Result := Duration;
  D := Duration.Date;
  { from the unit that was rounded to the next larger one, and so on }
  Unit_ := SmallestUnit;
  while Unit_ < LargestUnit do
  begin
    Inc(Unit_);
    { weeks only count if they are the largest unit }
    if (Unit_ = TUnit.kWeek) and (LargestUnit <> TUnit.kWeek) then
      Continue;
    case Unit_ of
      TUnit.kYear: Longer := TDateDuration.Create(D.Years + Sign, 0, 0, 0);
      TUnit.kMonth: Longer := TDateDuration.Create(Result.Date.Years, D.Months + Sign, 0, 0);
    else
      Longer := TDateDuration.Create(Result.Date.Years, Result.Date.Months, D.Weeks + Sign, 0);
    end;
    { one more of this unit: is the end there already? }
    Beyond := Ns - Origin.EpochOf(DateAdd(Origin.Calendar, Origin.DateTime.Date, Longer, TOverflow.kConstrain));
    { not yet, so it stays as it is }
    if Beyond.Sign = -Sign then
      Break;
    Result := TInternalDuration.FromDate(Longer);
  end;
end;

function RoundRelativeDuration(const Duration: TInternalDuration; const Origin: TOrigin; const DestinationNs: TInt128;
  const Options: TRoundingOptions): TInternalDuration;
var
  Sign: LongInt;
  Nudge: TNudge;
begin
  Sign := SignOf(Duration);
  { days in a zone may differ in length, as months do }
  if IsCalendarUnit(Options.SmallestUnit) or Origin.HasZone and (Options.SmallestUnit = TUnit.kDay) then
    Nudge := NudgeCalendarUnit(Duration, Sign, Origin, DestinationNs, Options)
  { hours and less in a zone }
  else if Origin.HasZone then
    Nudge := NudgeToZonedTime(Duration, Sign, Origin, Options)
  { every day has 24 hours }
  else
    Nudge := NudgeToDayOrTime(Duration, DestinationNs, Options);
  Result := Nudge.Duration;
  { it has grown, and may now fill a larger unit }
  if Nudge.IsExpanded and (Options.SmallestUnit <> TUnit.kWeek) then
    Result := BubbleRelativeDuration(Result, Sign, Nudge.Ns, Origin, Options.LargestUnit,
      LargerUnit(Options.SmallestUnit, TUnit.kDay));
end;

function TotalRelativeDuration(const Duration: TInternalDuration; const Origin: TOrigin; const DestinationNs: TInt128;
  Unit_: TUnit): Double;
var
  Window: TWindow;
  IsExpanded: Boolean;
  Sign: LongInt;
  Divisor: TInt128;
begin
  { the unit has a fixed length }
  if not IsCalendarUnit(Unit_) and not (Origin.HasZone and (Unit_ = TUnit.kDay)) then
    Exit(Duration.Time.AddDays(Duration.Date.Days).Total(Unit_));
  Sign := SignOf(Duration);
  Window := FindWindow(Duration, Sign, Origin, DestinationNs, RoundingOptions(Unit_, Unit_, TRoundingMode.kTrunc, 1),
    IsExpanded);
  Divisor := Window.EndNs - Window.StartNs;
  { the whole ones, and how far it is on the way to the next }
  Result := DivideToDouble(TInt128(Window.R1) * Divisor + (DestinationNs - Window.StartNs) * Sign, Divisor.ToDouble);
end;

function DateTimeDifference(const One, Two: TIsoDateTime; Calendar: TCalendarKind; LargestUnit: TUnit):
  TInternalDuration;
var
  Time: TTimeDuration;
  TimeSign: LongInt;
  Adjusted: TIsoDate;
  Largest: TUnit;
  D: TDateDuration;
begin
  { the times alone }
  Time := One.Time.DifferenceTo(Two.Time);
  TimeSign := Time.Sign;
  Adjusted := Two.Date;
  { does the time go the other way than the date? }
  if (TimeSign <> 0) and (TimeSign * One.Date.Compare(Two.Date) > 0) then
  begin
    { The time goes the other way: one day less. }
    Adjusted := TIsoDate.Balance(Adjusted.Year, Adjusted.Month, Adjusted.Day + TimeSign);
    Time := Time.AddDays(-TimeSign);
  end;
  Adjusted.CheckWithinLimits;
  Largest := LargerUnit(LargestUnit, TUnit.kDay);
  { days are the same in all calendars }
  if Largest = TUnit.kDay then
    D := TDateDuration.Unchecked(0, 0, 0, Adjusted.ToEpochDays - One.Date.ToEpochDays)
  else
    D := DateUntil(Calendar, One.Date, Adjusted, Largest);
  { the largest unit is a time: days become hours and less }
  if Largest <> LargestUnit then
  begin
    Time := Time.AddDays(D.Days);
    D.Days := 0;
  end;
  Result := TInternalDuration.Create(D, Time);
end;

end.
