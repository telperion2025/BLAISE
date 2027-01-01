{ temporal_rs.builtins - what Temporal's objects can do. After temporal_rs 0.2.3's builtins/core/ (instant.rs,
  plain_date.rs, plain_date_time.rs, plain_month_day.rs, plain_time.rs, plain_year_month.rs, zoned_date_time.rs and
  duration.rs), parsed_intermediates.rs and options/relative_to.rs. With what Chromium
  corrected, which became 0.2.4. Copyright (c) the temporal_rs developers. Pascal
  version copyright (c) 2026 Andrew Christison. MIT licence, see licences/temporal_rs.txt. }
unit temporal_rs.builtins;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  temporal_rs.int128, temporal_rs.options, temporal_rs.duration, temporal_rs.iso, temporal_rs.calendar,
  temporal_rs.time_zone, temporal_rs.parsers, ixdtf, icu_calendar;

type
  { a day, or if it is of a PlainYearMonth or a PlainMonthDay one that is in this month or has this name }
  TPlainDate = record
    Iso: TIsoDate;
    Calendar: TCalendarKind;
  end;

  TPlainDateTime = record
    Iso: TIsoDateTime;
    Calendar: TCalendarKind;
  end;

  TZonedDateTime = record
    { since 1970 began in UTC }
    Ns: TInt128;
    Calendar: TCalendarKind;
    Zone: TTimeZone;
    { how far the clocks are ahead then, in nanoseconds }
    Offset: Int64;
    function DateTime: TIsoDateTime;
  end;

  { what a duration is relative to }
  TRelativeKind = (kNone, kPlainDate, kZonedDateTime);

  TRelativeTo = record
    Kind: TRelativeKind;
    Date: TPlainDate;
    Zoned: TZonedDateTime;
  end;

function PlainDate(const Iso: TIsoDate; Calendar: TCalendarKind): TPlainDate;
function PlainDateTime(const Iso: TIsoDateTime; Calendar: TCalendarKind): TPlainDateTime;
{ Ns must be within the limits: this fails if it is not }
function ZonedDateTime(const Ns: TInt128; const Zone: TTimeZone; Calendar: TCalendarKind): TZonedDateTime;

{ --- PlainDate --- }

function PlainDateFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
function PlainDateFromText(const R: TParseRecord): TPlainDate;
function PlainDateWith(const Date: TPlainDate; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
function PlainDateAdd(const Date: TPlainDate; const Duration: TDuration; Overflow: TOverflow): TPlainDate;
function PlainDateDifference(Operation: TDifferenceOperation; const Date, Other: TPlainDate;
  const Options: TRoundingOptions): TDuration;
function PlainDateToYearMonth(const Date: TPlainDate): TPlainDate;
function PlainDateToMonthDay(const Date: TPlainDate): TPlainDate;
function PlainDateToText(const Date: TPlainDate; Show: TDisplayCalendar): ShortString;
{ Without a time the day begins then }
function PlainDateToZoned(const Date: TPlainDate; const Zone: TTimeZone; HasTime: Boolean; const Time: TIsoTime):
  TZonedDateTime;

{ --- PlainTime --- }

function PlainTimeFromPartial(const Partial: TPartialTime; Overflow: TOverflow): TIsoTime;
function PlainTimeWith(const Time: TIsoTime; const Partial: TPartialTime; Overflow: TOverflow): TIsoTime;
function PlainTimeAdd(const Time: TIsoTime; const Duration: TDuration): TIsoTime;
function PlainTimeDifference(Operation: TDifferenceOperation; const Time, Other: TIsoTime;
  const Options: TRoundingOptions): TDuration;
function PlainTimeRound(const Time: TIsoTime; const Options: TRoundingOptions): TIsoTime;
function PlainTimeToText(const Time: TIsoTime; const Options: TToStringOptions): ShortString;

{ --- PlainDateTime --- }

function PlainDateTimeFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; const Time: TPartialTime;
  Overflow: TOverflow): TPlainDateTime;
function PlainDateTimeFromText(const R: TParseRecord): TPlainDateTime;
function PlainDateTimeWith(const DateTime: TPlainDateTime; const Fields: TCalendarFields; const Time: TPartialTime;
  Overflow: TOverflow): TPlainDateTime;
function PlainDateTimeAdd(const DateTime: TPlainDateTime; const Duration: TDuration; Overflow: TOverflow):
  TPlainDateTime;
function PlainDateTimeDifference(Operation: TDifferenceOperation; const DateTime, Other: TPlainDateTime;
  const Options: TRoundingOptions): TDuration;
function PlainDateTimeRound(const DateTime: TPlainDateTime; const Options: TRoundingOptions): TPlainDateTime;
function PlainDateTimeToText(const DateTime: TPlainDateTime; const Options: TToStringOptions; Show: TDisplayCalendar):
  ShortString;
function PlainDateTimeToZoned(const DateTime: TPlainDateTime; const Zone: TTimeZone; Disambiguation: TDisambiguation):
  TZonedDateTime;

{ --- PlainYearMonth and PlainMonthDay --- }

function PlainYearMonth(Year, Month, ReferenceDay: LongInt; Calendar: TCalendarKind): TPlainDate;
function PlainYearMonthFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow):
  TPlainDate;
function PlainYearMonthFromText(const R: TParseRecord): TPlainDate;
function PlainYearMonthWith(const Date: TPlainDate; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
function PlainYearMonthAdd(const Date: TPlainDate; const Duration: TDuration; Overflow: TOverflow): TPlainDate;
function PlainYearMonthDifference(Operation: TDifferenceOperation; const Date, Other: TPlainDate;
  const Options: TRoundingOptions): TDuration;
function PlainYearMonthToDate(const Date: TPlainDate; const Fields: TCalendarFields): TPlainDate;

function PlainMonthDay(Month, Day: LongInt; Calendar: TCalendarKind; ReferenceYear: LongInt): TPlainDate;
function PlainMonthDayFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow):
  TPlainDate;
function PlainMonthDayFromText(const R: TParseRecord): TPlainDate;
function PlainMonthDayWith(const Date: TPlainDate; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
function PlainMonthDayToDate(const Date: TPlainDate; const Fields: TCalendarFields): TPlainDate;

{ --- Instant: nanoseconds --- }

function InstantFromText(const R: TParseRecord): TInt128;
function InstantAdd(const Ns: TInt128; const Duration: TDuration): TInt128;
function InstantDifference(Operation: TDifferenceOperation; const Ns, Other: TInt128; const Options: TRoundingOptions):
  TDuration;
function InstantRound(const Ns: TInt128; const Options: TRoundingOptions): TInt128;
{ in UTC, with a Z, or as the clocks show it in the zone }
function InstantToText(const Ns: TInt128; HasZone: Boolean; const Zone: TTimeZone; const Options: TToStringOptions):
  ShortString;

{ --- ZonedDateTime --- }

function ZonedDateTimeFromPartial(Calendar: TCalendarKind; const Zone: TTimeZone; const Fields: TCalendarFields;
  const Time: TPartialTime; HasOffset: Boolean; Offset: Int64; Overflow: TOverflow; Disambiguation: TDisambiguation;
  OffsetOption: TOffsetDisambiguation): TZonedDateTime;
function ZonedDateTimeFromText(const R: TParseRecord; Disambiguation: TDisambiguation;
  OffsetOption: TOffsetDisambiguation): TZonedDateTime;
function ZonedDateTimeWith(const Zoned: TZonedDateTime; const Fields: TCalendarFields; const Time: TPartialTime;
  HasOffset: Boolean; Offset: Int64; Overflow: TOverflow; Disambiguation: TDisambiguation;
  OffsetOption: TOffsetDisambiguation): TZonedDateTime;
function ZonedDateTimeWithTime(const Zoned: TZonedDateTime; HasTime: Boolean; const Time: TIsoTime): TZonedDateTime;
function ZonedDateTimeAdd(const Zoned: TZonedDateTime; const Duration: TDuration; Overflow: TOverflow): TZonedDateTime;
function ZonedDateTimeDifference(Operation: TDifferenceOperation; const Zoned, Other: TZonedDateTime;
  const Options: TRoundingOptions): TDuration;
function ZonedDateTimeEquals(const Zoned, Other: TZonedDateTime): Boolean;
function ZonedDateTimeRound(const Zoned: TZonedDateTime; const Options: TRoundingOptions): TZonedDateTime;
function ZonedDateTimeToText(const Zoned: TZonedDateTime; const Options: TToStringOptions; ShowOffset: TDisplayOffset;
  ShowZone: TDisplayTimeZone; ShowCalendar: TDisplayCalendar): ShortString;
function HoursInDay(const Zoned: TZonedDateTime): Double;
{ False if there is none }
function ZonedDateTimeTransition(const Zoned: TZonedDateTime; IsNext: Boolean; out Found: TZonedDateTime): Boolean;

{ --- Duration --- }

function RelativeToNone: TRelativeTo;
function RelativeToFromText(Text: PAnsiChar; Length: LongInt): TRelativeTo;
{ less than, equal to or greater than 0 }
function DurationCompare(const One, Two: TDuration; const RelativeTo: TRelativeTo): LongInt;
function DurationRound(const Duration: TDuration; const Options: TRoundingOptions; const RelativeTo: TRelativeTo):
  TDuration;
function DurationTotal(const Duration: TDuration; Unit_: TUnit; const RelativeTo: TRelativeTo): Double;
function DurationToText(const Duration: TDuration; const Options: TToStringOptions): ShortString;

implementation

uses
  temporal_rs.relative;

const
  kSecond = Int64(1000000000);
  kMinute = 60 * kSecond;

function PlainDate(const Iso: TIsoDate; Calendar: TCalendarKind): TPlainDate;
begin
  Result.Iso := Iso;
  Result.Calendar := Calendar;
end;

function PlainDateTime(const Iso: TIsoDateTime; Calendar: TCalendarKind): TPlainDateTime;
begin
  Result.Iso := Iso;
  Result.Calendar := Calendar;
end;

function TZonedDateTime.DateTime: TIsoDateTime;
begin
  Result := TIsoDateTime.FromEpoch(Ns, Offset);
end;

function ZonedDateTime(const Ns: TInt128; const Zone: TTimeZone; Calendar: TCalendarKind): TZonedDateTime;
begin
  CheckInstant(Ns);
  Result.Ns := Ns;
  Result.Zone := Zone;
  Result.Calendar := Calendar;
  Result.Offset := Zone.OffsetAt(Ns);
end;

{ the offset is known already }
function MakeZoned(const Epoch: TEpochAndOffset; const Zone: TTimeZone; Calendar: TCalendarKind): TZonedDateTime;
begin
  CheckInstant(Epoch.Ns);
  Result.Ns := Epoch.Ns;
  Result.Offset := Epoch.Offset;
  Result.Zone := Zone;
  Result.Calendar := Calendar;
end;

function MakeOrigin(const DateTime: TIsoDateTime; Calendar: TCalendarKind): TOrigin;
begin
  Result.DateTime := DateTime;
  Result.Calendar := Calendar;
  { no zone: the time counts as if it was UTC }
  Result.HasZone := False;
  Result.Zone := TTimeZone.FromMinutes(0);
  Result.Ns := DateTime.ToNanoseconds;
end;

function ZonedOrigin(const Zoned: TZonedDateTime): TOrigin;
begin
  Result.DateTime := Zoned.DateTime;
  Result.Calendar := Zoned.Calendar;
  Result.HasZone := True;
  Result.Zone := Zoned.Zone;
  Result.Ns := Zoned.Ns;
end;

procedure RequireFields(IsEmpty: Boolean);
begin
  { nothing at all was given }
  if IsEmpty then
    Fail(TErrorKind.kType, kEmptyFieldsIsInvalid);
end;

function ZeroDuration: TDuration;
begin
  Result := TDuration.FromDate(ZeroDateDuration);
end;

function Directed(Operation: TDifferenceOperation; const Duration: TDuration): TDuration;
begin
  { the same difference the other way round }
  if Operation = TDifferenceOperation.kSince then
    Result := Duration.Negated
  else
    Result := Duration;
end;

{ --- PlainDate --- }

function PlainDateFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
begin
  { a year, a month and a day are needed, each in one of its forms }
  if not (Fields.HasYear or Fields.HasEra and Fields.HasEraYear) or not (Fields.HasMonth or Fields.HasMonthCode) or
    not Fields.HasDay then
    Fail(TErrorKind.kType, 'Invalid PlainDate fields provided.');
  Result := PlainDate(DateFromFields(Calendar, Fields, Overflow), Calendar);
end;

function PlainDateFromText(const R: TParseRecord): TPlainDate;
begin
  Result.Calendar := CalendarOf(R);
  { the time is not used, but it must be right }
  TimeOf(R);
  Result.Iso := TIsoDate.CreateWithOverflow(R.Year, R.Month, R.Day, TOverflow.kReject);
end;

function PlainDateWith(const Date: TPlainDate; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
begin
  RequireFields(Fields.IsEmpty);
  Result := PlainDate(DateFromFields(Date.Calendar, Fields.WithFallback(Date.Calendar, Date.Iso, True), Overflow),
    Date.Calendar);
end;

function PlainDateAdd(const Date: TPlainDate; const Duration: TDuration; Overflow: TOverflow): TPlainDate;
begin
  { the time counts only as far as it makes whole days }
  Result := PlainDate(DateAdd(Date.Calendar, Date.Iso, Duration.ToInternalWith24HourDays.ToDateDurationWithoutTime,
    Overflow), Date.Calendar);
end;

function DateDifference(const One, Two: TIsoDate; Calendar: TCalendarKind; LargestUnit: TUnit): TDateDuration;
begin
  if One.Compare(Two) = 0 then
    Exit(ZeroDateDuration);
  { days are the same in all calendars }
  if LargestUnit = TUnit.kDay then
    Result := TDateDuration.Create(0, 0, 0, Two.ToEpochDays - One.ToEpochDays)
  else
    Result := DateUntil(Calendar, One, Two, LargestUnit);
end;

function PlainDateDifference(Operation: TDifferenceOperation; const Date, Other: TPlainDate;
  const Options: TRoundingOptions): TDuration;
var
  Resolved: TRoundingOptions;
  Duration: TInternalDuration;
begin
  if Date.Calendar <> Other.Calendar then
    FailRange('Calendars are for difference operation are not the same.');
  Resolved := ResolveDifference(Options, Operation, TUnitGroup.kDate, TUnit.kDay, TUnit.kDay);
  { the same day }
  if Date.Iso.Compare(Other.Iso) = 0 then
    Exit(ZeroDuration);
  Duration := TInternalDuration.FromDate(DateDifference(Date.Iso, Other.Iso, Date.Calendar, Resolved.LargestUnit));
  { it is rounded, unless every day counts }
  if (Resolved.SmallestUnit <> TUnit.kDay) or (Resolved.Increment <> 1) then
    Duration := RoundRelativeDuration(Duration, MakeOrigin(TIsoDateTime.Unchecked(Date.Iso, kMidnight), Date.Calendar),
      Other.Iso.ToNanoseconds, Resolved);
  Result := Directed(Operation, TDuration.FromInternal(Duration, TUnit.kDay));
end;

function NoFields: TCalendarFields;
begin
  Result.Clear;
end;

function PlainDateToYearMonth(const Date: TPlainDate): TPlainDate;
begin
  Result := PlainDate(YearMonthFromFields(Date.Calendar, NoFields.WithFallback(Date.Calendar, Date.Iso, False),
    TOverflow.kConstrain), Date.Calendar);
end;

function PlainDateToMonthDay(const Date: TPlainDate): TPlainDate;
begin
  Result := PlainDate(MonthDayFromFields(Date.Calendar, NoFields.WithFallback(Date.Calendar, Date.Iso, True),
    TOverflow.kConstrain), Date.Calendar);
end;

function PlainDateToText(const Date: TPlainDate; Show: TDisplayCalendar): ShortString;
begin
  Result := FormatDate(Date.Iso) + FormatCalendar(Date.Calendar, Show);
end;

function PlainDateToZoned(const Date: TPlainDate; const Zone: TTimeZone; HasTime: Boolean; const Time: TIsoTime):
  TZonedDateTime;
var
  Epoch: TEpochAndOffset;
begin
  { at this time, or when the day begins }
  if HasTime then
    Epoch := Zone.EpochOf(TIsoDateTime.Create(Date.Iso, Time), TDisambiguation.kCompatible)
  else
    Epoch := Zone.StartOfDay(Date.Iso);
  Result := MakeZoned(Epoch, Zone, Date.Calendar);
end;

{ --- PlainTime --- }

function PlainTimeFromPartial(const Partial: TPartialTime; Overflow: TOverflow): TIsoTime;
begin
  if Partial.IsEmpty then
    Fail(TErrorKind.kType, 'PartialTime cannot be empty.');
  { what is not given is 0 }
  Result := kMidnight.With_(Partial, Overflow);
end;

function PlainTimeWith(const Time: TIsoTime; const Partial: TPartialTime; Overflow: TOverflow): TIsoTime;
begin
  RequireFields(Partial.IsEmpty);
  Result := Time.With_(Partial, Overflow);
end;

function PlainTimeAdd(const Time: TIsoTime; const Duration: TDuration): TIsoTime;
var
  Days: Int64;
begin
  { the days that it goes over are not kept }
  Result := Time.Add(Duration.Time, Days);
end;

function PlainTimeDifference(Operation: TDifferenceOperation; const Time, Other: TIsoTime;
  const Options: TRoundingOptions): TDuration;
var
  Resolved: TRoundingOptions;
begin
  Resolved := ResolveDifference(Options, Operation, TUnitGroup.kTime, TUnit.kHour, TUnit.kNanosecond);
  Result := Directed(Operation, TDuration.FromInternal(TInternalDuration.Combine(ZeroDateDuration,
    Time.DifferenceTo(Other).Round(Resolved.Length, Resolved.RoundingMode)), Resolved.LargestUnit));
end;

function PlainTimeRound(const Time: TIsoTime; const Options: TRoundingOptions): TIsoTime;
var
  Days: Int64;
begin
  Result := Time.Round(ResolveTimeRounding(Options), Days);
end;

function PlainTimeToText(const Time: TIsoTime; const Options: TToStringOptions): ShortString;
var
  Digits: LongInt;
  Days: Int64;
begin
  Result := FormatTime(Time.Round(Options.Resolve(Digits), Days), Digits);
end;

{ --- PlainDateTime --- }

function PlainDateTimeFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; const Time: TPartialTime;
  Overflow: TOverflow): TPlainDateTime;
var
  Date: TIsoDate;
begin
  if Fields.IsEmpty and Time.IsEmpty then
    Fail(TErrorKind.kType, 'PartialDateTime cannot be empty.');
  Date := DateFromFields(Calendar, Fields, Overflow);
  Result := PlainDateTime(TIsoDateTime.Create(Date, kMidnight.With_(Time, Overflow)), Calendar);
end;

function PlainDateTimeFromText(const R: TParseRecord): TPlainDateTime;
var
  Time: TIsoTime;
begin
  Result.Calendar := CalendarOf(R);
  { even a time that is not used must be right }
  Time := TimeOf(R);
  Result.Iso := TIsoDateTime.Create(TIsoDate.CreateWithOverflow(R.Year, R.Month, R.Day, TOverflow.kReject), Time);
end;

function PlainDateTimeWith(const DateTime: TPlainDateTime; const Fields: TCalendarFields; const Time: TPartialTime;
  Overflow: TOverflow): TPlainDateTime;
var
  Date: TIsoDate;
begin
  RequireFields(Fields.IsEmpty and Time.IsEmpty);
  { what is not given stays as it was }
  Date := DateFromFields(DateTime.Calendar, Fields.WithFallback(DateTime.Calendar, DateTime.Iso.Date, True), Overflow);
  Result := PlainDateTime(TIsoDateTime.Create(Date, DateTime.Iso.Time.With_(Time, Overflow)), DateTime.Calendar);
end;

function PlainDateTimeAdd(const DateTime: TPlainDateTime; const Duration: TDuration; Overflow: TOverflow):
  TPlainDateTime;
var
  Internal: TInternalDuration;
  Days: Int64;
  Time: TIsoTime;
  Date: TIsoDate;
begin
  { the time first; the days it goes over are added to the date }
  Internal := Duration.ToInternalWith24HourDays;
  Time := DateTime.Iso.Time.Add(Internal.Time, Days);
  Date := DateAdd(DateTime.Calendar, DateTime.Iso.Date, TDateDuration.Create(Internal.Date.Years, Internal.Date.Months,
    Internal.Date.Weeks, Days), Overflow);
  Result := PlainDateTime(TIsoDateTime.Create(Date, Time), DateTime.Calendar);
end;

{ Options are resolved }
function RoundedDateTimeDifference(const One, Two: TIsoDateTime; Calendar: TCalendarKind;
  const Options: TRoundingOptions): TInternalDuration;
begin
  if One.Compare(Two) = 0 then
    Exit(TInternalDuration.FromDate(ZeroDateDuration));
  One.CheckWithinLimits;
  Two.CheckWithinLimits;
  Result := DateTimeDifference(One, Two, Calendar, Options.LargestUnit);
  { it is rounded, unless every nanosecond counts }
  if (Options.SmallestUnit <> TUnit.kNanosecond) or (Options.Increment <> 1) then
    Result := RoundRelativeDuration(Result, MakeOrigin(One, Calendar), Two.ToNanoseconds, Options);
end;

function PlainDateTimeDifference(Operation: TDifferenceOperation; const DateTime, Other: TPlainDateTime;
  const Options: TRoundingOptions): TDuration;
var
  Resolved: TRoundingOptions;
begin
  if DateTime.Calendar <> Other.Calendar then
    FailRange('Calendar must be the same when diffing two PlainDateTimes');
  Resolved := ResolveDifference(Options, Operation, TUnitGroup.kDateTime, TUnit.kDay, TUnit.kNanosecond);
  if DateTime.Iso.Compare(Other.Iso) = 0 then
    Exit(ZeroDuration);
  Result := Directed(Operation, TDuration.FromInternal(RoundedDateTimeDifference(DateTime.Iso, Other.Iso,
    DateTime.Calendar, Resolved), Resolved.LargestUnit));
end;

function PlainDateTimeRound(const DateTime: TPlainDateTime; const Options: TRoundingOptions): TPlainDateTime;
var
  Resolved: TRoundingOptions;
begin
  Resolved := ResolveDateTimeRounding(Options);
  { nothing to round }
  if Resolved.IsNoop then
    Exit(DateTime);
  Result := PlainDateTime(DateTime.Iso.Round(Resolved), DateTime.Calendar);
end;

function PlainDateTimeToText(const DateTime: TPlainDateTime; const Options: TToStringOptions; Show: TDisplayCalendar):
  ShortString;
var
  Digits: LongInt;
  Rounded: TIsoDateTime;
begin
  { rounding may lead into the next day }
  Rounded := DateTime.Iso.Round(Options.Resolve(Digits));
  Rounded.CheckWithinLimits;
  Result := FormatDate(Rounded.Date) + 'T' + FormatTime(Rounded.Time, Digits) + FormatCalendar(DateTime.Calendar, Show);
end;

function PlainDateTimeToZoned(const DateTime: TPlainDateTime; const Zone: TTimeZone; Disambiguation: TDisambiguation):
  TZonedDateTime;
begin
  Result := MakeZoned(Zone.EpochOf(DateTime.Iso, Disambiguation), Zone, DateTime.Calendar);
end;

{ --- PlainYearMonth --- }

procedure CheckYearMonth(const Date: TIsoDate);
begin
  if not IsYearMonthWithinLimits(Date.Year, Date.Month) then
    FailRange('Exceeded valid range.');
end;

function PlainYearMonth(Year, Month, ReferenceDay: LongInt; Calendar: TCalendarKind): TPlainDate;
begin
  Result := PlainDate(TIsoDate.Regulate(Year, Month, ReferenceDay, TOverflow.kReject), Calendar);
  CheckYearMonth(Result.Iso);
end;

function PlainYearMonthFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow):
  TPlainDate;
begin
  Result := PlainDate(YearMonthFromFields(Calendar, Fields, Overflow), Calendar);
end;

{ year and month alone }
function YearMonthFieldsOf(const Date: TPlainDate): TCalendarFields;
begin
  Result := NoFields.WithFallback(Date.Calendar, Date.Iso, False);
end;

function PlainYearMonthFromText(const R: TParseRecord): TPlainDate;
begin
  Result.Calendar := CalendarOf(R);
  { the time is not used, but it must be right }
  TimeOf(R);
  Result.Iso := TIsoDate.Create(R.Year, R.Month, R.Day);
  CheckYearMonth(Result.Iso);
  { to the day that stands for the month in this calendar }
  Result := PlainYearMonthFromPartial(Result.Calendar, YearMonthFieldsOf(Result), TOverflow.kConstrain);
end;

function PlainYearMonthWith(const Date: TPlainDate; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
begin
  RequireFields(Fields.IsEmpty);
  Result := PlainYearMonthFromPartial(Date.Calendar, Fields.WithFallback(Date.Calendar, Date.Iso, False), Overflow);
end;

function FirstOfMonth(const Date: TPlainDate): TIsoDate;
var
  Fields: TCalendarFields;
begin
  Fields := YearMonthFieldsOf(Date);
  Fields.SetDay(1);
  Result := DateFromFields(Date.Calendar, Fields, TOverflow.kConstrain);
end;

function PlainYearMonthAdd(const Date: TPlainDate; const Duration: TDuration; Overflow: TOverflow): TPlainDate;
var
  D: TDateDuration;
  Added: TCalendarDate;
  Fields: TCalendarFields;
begin
  D := Duration.Date;
  { anything shorter than a month makes no sense here }
  if (D.Weeks <> 0) or (D.Days <> 0) or (Duration.Time.Sign <> 0) then
    FailRange('Can only add years or months to PlainYearMonth.');
  { from the first of the month on }
  Added := DateInCalendar(Date.Calendar, DateAdd(Date.Calendar, FirstOfMonth(Date), D, Overflow));
  { only the year and the month stay }
  Fields.Clear;
  Fields.SetMonthCode(Added.MonthCode);
  Fields.SetYear(Added.Year);
  Result := PlainYearMonthFromPartial(Date.Calendar, Fields, Overflow);
end;

function PlainYearMonthDifference(Operation: TDifferenceOperation; const Date, Other: TPlainDate;
  const Options: TRoundingOptions): TDuration;
const
  kNotAllowed = [TUnit.kWeek, TUnit.kDay];
var
  Resolved: TRoundingOptions;
  One, Two: TIsoDate;
  D: TDateDuration;
  Duration: TInternalDuration;
begin
  if Date.Calendar <> Other.Calendar then
    FailRange('Calendars for difference operation are not the same.');
  if (Options.LargestUnit in kNotAllowed) or (Options.SmallestUnit in kNotAllowed) then
    FailRange('Weeks and days are not allowed in this operation.');
  Resolved := ResolveDifference(Options, Operation, TUnitGroup.kDate, TUnit.kYear, TUnit.kMonth);
  if Date.Iso.Compare(Other.Iso) = 0 then
    Exit(ZeroDuration);
  { from the first of one month to the first of the other }
  One := FirstOfMonth(Date);
  Two := FirstOfMonth(Other);
  D := DateUntil(Date.Calendar, One, Two, Resolved.LargestUnit);
  { only years and months are left }
  Duration := TInternalDuration.FromDate(TDateDuration.Create(D.Years, D.Months, 0, 0));
  if (Resolved.SmallestUnit <> TUnit.kMonth) or (Resolved.Increment <> 1) then
    Duration := RoundRelativeDuration(Duration, MakeOrigin(TIsoDateTime.Unchecked(One, kMidnight), Date.Calendar),
      Two.ToNanoseconds, Resolved);
  Result := Directed(Operation, TDuration.FromInternal(Duration, TUnit.kDay));
end;

function PlainYearMonthToDate(const Date: TPlainDate; const Fields: TCalendarFields): TPlainDate;
var
  Old: TCalendarDate;
  Whole: TCalendarFields;
begin
  { the day is what the month does not have }
  if not Fields.HasDay then
    Fail(TErrorKind.kType, 'CalendarFields must contain a day field');
  Old := DateInCalendar(Date.Calendar, Date.Iso);
  Whole.Clear;
  Whole.SetYear(Old.Year);
  Whole.SetMonthCode(Old.MonthCode);
  Whole.SetDay(Fields.Day);
  Result := PlainDate(DateFromFields(Date.Calendar, Whole, TOverflow.kConstrain), Date.Calendar);
end;

{ --- PlainMonthDay --- }

function PlainMonthDay(Month, Day: LongInt; Calendar: TCalendarKind; ReferenceYear: LongInt): TPlainDate;
begin
  Result := PlainDate(TIsoDate.CreateWithOverflow(ReferenceYear, Month, Day, TOverflow.kReject), Calendar);
end;

function PlainMonthDayFromPartial(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow):
  TPlainDate;
begin
  Result := PlainDate(MonthDayFromFields(Calendar, Fields, Overflow), Calendar);
end;

function PlainMonthDayFromText(const R: TParseRecord): TPlainDate;
var
  Date: TCalendarDate;
  Fields: TCalendarFields;
begin
  Result.Calendar := CalendarOf(R);
  TimeOf(R);
  Result.Iso := TIsoDate.Create(R.Year, R.Month, R.Day);
  { 1972 is a leap year, so every day is in it }
  if Result.Calendar = TCalendarKind.kIso then
  begin
    Result.Iso.Year := 1972;
    Exit;
  end;
  Result.Iso.CheckWithinLimits;
  { the name of the month and the day, without the year }
  Date := DateInCalendar(Result.Calendar, Result.Iso);
  Fields.Clear;
  Fields.SetMonthCode(Date.MonthCode);
  Fields.SetDay(Date.Day);
  Result := PlainMonthDayFromPartial(Result.Calendar, Fields, TOverflow.kConstrain);
end;

function PlainMonthDayWith(const Date: TPlainDate; const Fields: TCalendarFields; Overflow: TOverflow): TPlainDate;
var
  Merged: TCalendarFields;
  Old: TCalendarDate;
begin
  RequireFields(Fields.IsEmpty);
  Merged := Fields;
  Old := DateInCalendar(Date.Calendar, Date.Iso);
  { what is not given stays as it was }
  if not Merged.HasDay then
    Merged.SetDay(Old.Day);
  if not Merged.HasMonth and not Merged.HasMonthCode then
    Merged.SetMonthCode(Old.MonthCode);
  Result := PlainMonthDayFromPartial(Date.Calendar, Merged, Overflow);
end;

function PlainMonthDayToDate(const Date: TPlainDate; const Fields: TCalendarFields): TPlainDate;
var
  Whole: TCalendarFields;
  Old: TCalendarDate;
begin
  Old := DateInCalendar(Date.Calendar, Date.Iso);
  Whole.Clear;
  Whole.SetMonthCode(Old.MonthCode);
  Whole.SetDay(Old.Day);
  { the year is what the day does not have }
  if Fields.HasYear then
    Whole.SetYear(Fields.Year)
  else if Fields.HasEra and Fields.HasEraYear then
  begin
    Whole.HasEra := True;
    Whole.Era := Fields.Era;
    Whole.HasEraYear := True;
    Whole.EraYear := Fields.EraYear;
  end
  else
    Fail(TErrorKind.kType, 'PartialDate must contain a year or era/era_year fields');
  Result := PlainDate(DateFromFields(Date.Calendar, Whole, TOverflow.kConstrain), Date.Calendar);
end;

{ --- Instant --- }

function InstantFromText(const R: TParseRecord): TInt128;
var
  Time: TIsoTime;
begin
  Time := TimeOf(R);
  { the time on the clock, less how far it is ahead }
  Result := TIsoDateTime.Unchecked(TIsoDate.Create(R.Year, R.Month, R.Day), Time).ToNanoseconds - OffsetOf(R.Offset);
  CheckInstant(Result);
end;

function AddToInstant(const Ns: TInt128; const Time: TTimeDuration): TInt128;
begin
  Result := Ns + Time.Ns;
  CheckInstant(Result);
end;

function InstantAdd(const Ns: TInt128; const Duration: TDuration): TInt128;
begin
  { a day has no fixed length, and there is no zone here }
  if IsDateUnit(Duration.DefaultLargestUnit) then
    FailRange(kLargestUnitCannotBeDateUnit);
  Result := AddToInstant(Ns, Duration.ToInternalWith24HourDays.Time);
end;

{ Options are resolved }
function RoundedInstantDifference(const Ns, Other: TInt128; const Options: TRoundingOptions): TInternalDuration;
begin
  Result := TInternalDuration.Create(ZeroDateDuration, TTimeDuration.Difference(Other, Ns).Round(Options.Length,
    Options.RoundingMode));
end;

function InstantDifference(Operation: TDifferenceOperation; const Ns, Other: TInt128; const Options: TRoundingOptions):
  TDuration;
var
  Resolved: TRoundingOptions;
begin
  Resolved := ResolveDifference(Options, Operation, TUnitGroup.kTime, TUnit.kSecond, TUnit.kNanosecond);
  Result := Directed(Operation, TDuration.FromInternal(RoundedInstantDifference(Ns, Other, Resolved),
    Resolved.LargestUnit));
end;

{ Options are resolved }
function RoundInstant(const Ns: TInt128; const Options: TRoundingOptions): TInt128;
begin
  if IsDateUnit(Options.SmallestUnit) then
    FailRange('Invalid unit provided for Instant::round.');
  Result := RoundAsIfPositive(Ns, Options.Length, Options.RoundingMode);
  CheckInstant(Result);
end;

function InstantRound(const Ns: TInt128; const Options: TRoundingOptions): TInt128;
begin
  Result := RoundInstant(Ns, ResolveInstantRounding(Options));
end;

function InstantToText(const Ns: TInt128; HasZone: Boolean; const Zone: TTimeZone; const Options: TToStringOptions):
  ShortString;
var
  Digits: LongInt;
  Rounded: TInt128;
  Local: TIsoDateTime;
  Offset: Int64;
begin
  { rounded first, and then as the clock shows it }
  Rounded := RoundInstant(Ns, Options.Resolve(Digits));
  Offset := 0;
  if HasZone then
    Offset := Zone.OffsetAt(Rounded);
  Local := TIsoDateTime.FromEpoch(Rounded, Offset);
  Result := FormatDate(Local.Date) + 'T' + FormatTime(Local.Time, Digits);
  if HasZone then
    Result := Result + FormatOffsetMinutes(Offset)
  else
    Result := Result + 'Z';
end;

{ --- ZonedDateTime --- }

{ The offset that is given may be wrong for the time zone: laws change after a text was written. IsExact if there was a
  Z, which says that the time is UTC but not how far the clocks were ahead. }
function InterpretOffset(const Date: TIsoDate; HasTime: Boolean; const Time: TIsoTime; IsExact, HasOffset: Boolean;
  Offset: Int64; const Zone: TTimeZone; Disambiguation: TDisambiguation; Option: TOffsetDisambiguation;
  MatchMinutes: Boolean): TEpochAndOffset;
var
  Local: TIsoDateTime;
  Candidates: TCandidates;
  LocalNs, Difference: TInt128;
  I: LongInt;
begin
  { no time: when the day begins }
  if not HasTime then
  begin
    TemporalAssert(not HasOffset);
    Exit(Zone.StartOfDay(Date));
  end;
  Local := TIsoDateTime.Unchecked(Date, Time);
  { there is no offset, or it does not matter: only the zone counts }
  if not HasOffset and not IsExact or HasOffset and (Option = TOffsetDisambiguation.kIgnore) then
    Exit(Zone.EpochOf(Local, Disambiguation));
  { only the offset counts, whatever the zone says }
  if not HasOffset or (Option = TOffsetDisambiguation.kUse) then
  begin
    if not HasOffset then
      Offset := 0;
    Local := TIsoDateTime.Balance(Date.Year, Date.Month, Date.Day, Time.Hour, Time.Minute, Time.Second,
      Time.Millisecond, Time.Microsecond, Time.Nanosecond - Offset);
    Local.Date.CheckDayRange;
    Result.Ns := Local.ToNanoseconds;
    CheckInstant(Result.Ns);
    Result.Offset := Zone.OffsetAt(Result.Ns);
    Exit;
  end;
  Date.CheckDayRange;
  LocalNs := Local.ToNanoseconds;
  { all times that the clock of the zone can mean }
  Candidates := Zone.PossibleEpochs(Local);
  for I := 0 to Candidates.Count - 1 do
  begin
    { does one of them have the offset that was given? }
    Difference := LocalNs - Candidates.Items[I].Ns;
    if (Difference = TInt128(Offset)) or MatchMinutes and
      (RoundToIncrement(Difference, kMinute, TRoundingMode.kHalfExpand) = TInt128(Offset)) then
      Exit(Candidates.Items[I]);
  end;
  { none of them has it }
  if Option = TOffsetDisambiguation.kReject then
    FailRange(kOffsetNeedsDisambiguation);
  Result := Zone.Disambiguate(Candidates, Local, Disambiguation);
end;

function ZonedDateTimeFromPartial(Calendar: TCalendarKind; const Zone: TTimeZone; const Fields: TCalendarFields;
  const Time: TPartialTime; HasOffset: Boolean; Offset: Int64; Overflow: TOverflow; Disambiguation: TDisambiguation;
  OffsetOption: TOffsetDisambiguation): TZonedDateTime;
var
  Date: TIsoDate;
begin
  Date := DateFromFields(Calendar, Fields, Overflow);
  Result := MakeZoned(InterpretOffset(Date, True, kMidnight.With_(Time, Overflow), False, HasOffset, Offset, Zone,
    Disambiguation, OffsetOption, False), Zone, Calendar);
end;

{ An offset without seconds may be a rounded one. }
function EpochFromText(const R: TParseRecord; const Zone: TTimeZone; const Date: TIsoDate;
  Disambiguation: TDisambiguation; OffsetOption: TOffsetDisambiguation): TEpochAndOffset;
var
  HasOffset: Boolean;
  Offset: Int64;
begin
  HasOffset := R.Offset.Kind in [TOffsetKind.kMinutes, TOffsetKind.kFull];
  Offset := 0;
  if HasOffset then
    Offset := OffsetOf(R.Offset);
  Result := InterpretOffset(Date, R.HasTime, TimeOf(R), R.Offset.Kind = TOffsetKind.kZ, HasOffset, Offset, Zone,
    Disambiguation, OffsetOption, R.Offset.Kind <> TOffsetKind.kFull);
end;

function ZonedDateTimeFromText(const R: TParseRecord; Disambiguation: TDisambiguation;
  OffsetOption: TOffsetDisambiguation): TZonedDateTime;
var
  Zone: TTimeZone;
  Calendar: TCalendarKind;
begin
  Zone := TTimeZone.FromRecord(R);
  Calendar := CalendarOf(R);
  Result := MakeZoned(EpochFromText(R, Zone, TIsoDate.CreateWithOverflow(R.Year, R.Month, R.Day, TOverflow.kReject),
    Disambiguation, OffsetOption), Zone, Calendar);
end;

function ZonedDateTimeWith(const Zoned: TZonedDateTime; const Fields: TCalendarFields; const Time: TPartialTime;
  HasOffset: Boolean; Offset: Int64; Overflow: TOverflow; Disambiguation: TDisambiguation;
  OffsetOption: TOffsetDisambiguation): TZonedDateTime;
var
  Local: TIsoDateTime;
  Date: TIsoDate;
begin
  RequireFields(Fields.IsEmpty and Time.IsEmpty and not HasOffset);
  Local := Zoned.DateTime;
  Date := DateFromFields(Zoned.Calendar, Fields.WithFallback(Zoned.Calendar, Local.Date, True), Overflow);
  { the offset stays as it was }
  if not HasOffset then
    Offset := Zoned.Offset;
  Result := MakeZoned(InterpretOffset(Date, True, Local.Time.With_(Time, Overflow), True, True, Offset, Zoned.Zone,
    Disambiguation, OffsetOption, False), Zoned.Zone, Zoned.Calendar);
end;

function ZonedDateTimeWithTime(const Zoned: TZonedDateTime; HasTime: Boolean; const Time: TIsoTime): TZonedDateTime;
var
  Date: TIsoDate;
  Epoch: TEpochAndOffset;
begin
  Date := Zoned.DateTime.Date;
  if HasTime then
    Epoch := Zoned.Zone.EpochOf(TIsoDateTime.Unchecked(Date, Time), TDisambiguation.kCompatible)
  else
    Epoch := Zoned.Zone.StartOfDay(Date);
  Result := MakeZoned(Epoch, Zoned.Zone, Zoned.Calendar);
end;

{ The date first, by the clock, then the time. }
function AddToZoned(const Zoned: TZonedDateTime; const Duration: TInternalDuration; Overflow: TOverflow): TInt128;
var
  Local: TIsoDateTime;
begin
  { no date: only so much time later }
  if Duration.Date.Sign = 0 then
    Exit(AddToInstant(Zoned.Ns, Duration.Time));
  Local := Zoned.DateTime;
  { the date by the calendar, and then the time as it passes }
  Local.Date := DateAdd(Zoned.Calendar, Local.Date, Duration.Date, Overflow);
  if not Local.IsWithinLimits then
    FailRange(kIntermediateDateTimeOutOfRange);
  Result := AddToInstant(Zoned.Zone.EpochOf(Local, TDisambiguation.kCompatible).Ns, Duration.Time);
end;

function ZonedDateTimeAdd(const Zoned: TZonedDateTime; const Duration: TDuration; Overflow: TOverflow): TZonedDateTime;
begin
  Result := ZonedDateTime(AddToZoned(Zoned, Duration.ToInternal, Overflow), Zoned.Zone, Zoned.Calendar);
end;

function ZonedDifference(const Zoned: TZonedDateTime; const Other: TInt128; LargestUnit: TUnit): TInternalDuration;
var
  Start, Finish, Intermediate: TIsoDateTime;
  Time: TTimeDuration;
  Sign, Correction, MaxCorrection: LongInt;
begin
  if Zoned.Ns = Other then
    Exit(TInternalDuration.FromDate(ZeroDateDuration));
  Start := Zoned.DateTime;
  Finish := Zoned.Zone.DateTimeAt(Other);
  { on the same day it is only a time }
  if Start.Date.Compare(Finish.Date) = 0 then
    Exit(TInternalDuration.Create(ZeroDateDuration, TTimeDuration.Difference(Other, Zoned.Ns)));
  Sign := (Other - Zoned.Ns).Sign;
  MaxCorrection := 1 + Ord(Sign > 0);
  { If the clock times go the other way it is one day less. And setting the clocks may make that one more. }
  Correction := Ord(Start.Time.DifferenceTo(Finish.Time).Sign = -Sign);
  repeat
    { whole days first, as the clock has them }
    Intermediate := TIsoDateTime.Unchecked(TIsoDate.Balance(Finish.Date.Year, Finish.Date.Month, Finish.Date.Day -
      Correction * Sign), Start.Time);
    Time := TTimeDuration.Difference(Other, Zoned.Zone.EpochOf(Intermediate, TDisambiguation.kCompatible).Ns);
    Inc(Correction);
  until (Time.Sign <> -Sign) or (Correction > MaxCorrection);
  Result := TInternalDuration.Create(DateDifference(Start.Date, Intermediate.Date, Zoned.Calendar,
    LargerUnit(LargestUnit, TUnit.kDay)), Time);
end;

{ Options are resolved }
function RoundedZonedDifference(const Zoned: TZonedDateTime; const Other: TInt128; const Options: TRoundingOptions):
  TInternalDuration;
begin
  { hours and what is shorter do not need a calendar }
  if not IsDateUnit(Options.LargestUnit) then
    Exit(RoundedInstantDifference(Zoned.Ns, Other, Options));
  Result := ZonedDifference(Zoned, Other, Options.LargestUnit);
  { it is rounded, unless every nanosecond counts }
  if (Options.SmallestUnit <> TUnit.kNanosecond) or (Options.Increment <> 1) then
    Result := RoundRelativeDuration(Result, ZonedOrigin(Zoned), Other, Options);
end;

function ZonedDateTimeDifference(Operation: TDifferenceOperation; const Zoned, Other: TZonedDateTime;
  const Options: TRoundingOptions): TDuration;
var
  Resolved: TRoundingOptions;
  Largest: TUnit;
begin
  if Zoned.Calendar <> Other.Calendar then
    FailRange(kCalendarMismatch);
  Resolved := ResolveDifference(Options, Operation, TUnitGroup.kDateTime, TUnit.kHour, TUnit.kNanosecond);
  Largest := Resolved.LargestUnit;
  { days only mean the same in the same zone }
  if IsDateUnit(Largest) then
  begin
    if not Zoned.Zone.Equals(Other.Zone) then
      FailRange(kTimeZoneMismatch);
    if Zoned.Ns = Other.Ns then
      Exit(ZeroDuration);
    Largest := TUnit.kHour;
  end;
  Result := Directed(Operation, TDuration.FromInternal(RoundedZonedDifference(Zoned, Other.Ns, Resolved), Largest));
end;

function ZonedDateTimeEquals(const Zoned, Other: TZonedDateTime): Boolean;
begin
  Result := (Zoned.Ns = Other.Ns) and Zoned.Zone.Equals(Other.Zone) and (Zoned.Calendar = Other.Calendar);
end;

procedure FindDay(const Zoned: TZonedDateTime; out Start, Finish: TEpochAndOffset);
var
  Date: TIsoDate;
begin
  { a day may be shorter or longer than 24 hours }
  Date := Zoned.DateTime.Date;
  Start := Zoned.Zone.StartOfDay(Date);
  Finish := Zoned.Zone.StartOfDay(TIsoDate.Balance(Date.Year, Date.Month, Date.Day + 1));
end;

function ZonedDateTimeRound(const Zoned: TZonedDateTime; const Options: TRoundingOptions): TZonedDateTime;
var
  Resolved: TRoundingOptions;
  Start, Finish: TEpochAndOffset;
  Now, Length, Rounded: TInt128;
  Local: TIsoDateTime;
begin
  Resolved := ResolveDateTimeRounding(Options);
  { nothing to round }
  if (Resolved.SmallestUnit = TUnit.kNanosecond) and (Resolved.Increment = 1) then
    Exit(Zoned);
  { the length of this very day }
  if Resolved.SmallestUnit = TUnit.kDay then
  begin
    FindDay(Zoned, Start, Finish);
    if Zoned.Ns < Start.Ns then
      FailRange(kZonedDateTimeOutOfDayBounds);
    Now := Zoned.Ns;
    { Where midnight comes twice, it may be after the day ended. }
    if Now >= Finish.Ns then
      Now := Finish.Ns - 1;
    Length := TTimeDuration.Difference(Finish.Ns, Start.Ns).Ns;
    { to its beginning or to its end }
    Rounded := RoundToIncrement(Now - Start.Ns, Length, Resolved.RoundingMode);
    if Rounded.Sign <> 0 then
      Start.Offset := Finish.Offset;
    Start.Ns := Start.Ns + Rounded;
    Exit(MakeZoned(Start, Zoned.Zone, Zoned.Calendar));
  end;
  { the time on the clock is rounded, and the offset stays if it can }
  Local := Zoned.DateTime.Round(Resolved);
  Result := MakeZoned(InterpretOffset(Local.Date, True, Local.Time, False, True, Zoned.Zone.OffsetAt(Zoned.Ns),
    Zoned.Zone, TDisambiguation.kCompatible, TOffsetDisambiguation.kPrefer, False), Zoned.Zone, Zoned.Calendar);
end;

function ZonedDateTimeToText(const Zoned: TZonedDateTime; const Options: TToStringOptions; ShowOffset: TDisplayOffset;
  ShowZone: TDisplayTimeZone; ShowCalendar: TDisplayCalendar): ShortString;
var
  Digits: LongInt;
  Rounded: TInt128;
  Local: TIsoDateTime;
  Offset: Int64;
begin
  { rounded first, and then as the clock shows it }
  Rounded := RoundInstant(Zoned.Ns, Options.Resolve(Digits));
  Offset := Zoned.Zone.OffsetAt(Rounded);
  Local := TIsoDateTime.FromEpoch(Rounded, Offset);
  Result := FormatDate(Local.Date) + 'T' + FormatTime(Local.Time, Digits);
  if ShowOffset <> TDisplayOffset.kNever then
    Result := Result + FormatOffsetMinutes(Offset);
  { a ! says that whoever reads it must understand it }
  if ShowZone = TDisplayTimeZone.kCritical then
    Result := Result + '[!' + Zoned.Zone.Identifier + ']'
  else if ShowZone <> TDisplayTimeZone.kNever then
    Result := Result + '[' + Zoned.Zone.Identifier + ']';
  Result := Result + FormatCalendar(Zoned.Calendar, ShowCalendar);
end;

function HoursInDay(const Zoned: TZonedDateTime): Double;
var
  Start, Finish: TEpochAndOffset;
begin
  { from the beginning of this day to that of the next, which need not be 24 hours }
  FindDay(Zoned, Start, Finish);
  Result := TTimeDuration.Difference(Finish.Ns, Start.Ns).Total(TUnit.kHour);
end;

function ZonedDateTimeTransition(const Zoned: TZonedDateTime; IsNext: Boolean; out Found: TZonedDateTime): Boolean;
var
  Ns: TInt128;
begin
  Found := Zoned;
  Result := Zoned.Zone.FindTransition(Zoned.Ns, IsNext, Ns);
  if Result then
    Found := ZonedDateTime(Ns, Zoned.Zone, Zoned.Calendar);
end;

{ --- Duration --- }

function RelativeToNone: TRelativeTo;
begin
  FillChar(Result, SizeOf(Result), 0);
end;

function RelativeToFromText(Text: PAnsiChar; Length: LongInt): TRelativeTo;
var
  R: TParseRecord;
  Error: PAnsiChar;
  Zone: TTimeZone;
  Calendar: TCalendarKind;
begin
  Result := RelativeToNone;
  { with Z it cannot be a date without a zone }
  if not ReadDateTime(Text, Length, R, Error) then
    R := ParseZonedDateTime(Text, Length);
  { no zone: the date alone is enough }
  if R.ZoneKind = TTimeZoneRecordKind.kNone then
  begin
    Result.Kind := TRelativeKind.kPlainDate;
    Calendar := CalendarOf(R);
    Result.Date := PlainDate(TIsoDate.CreateWithOverflow(R.Year, R.Month, R.Day, TOverflow.kReject), Calendar);
    Exit;
  end;
  { a date and a time in a zone }
  Result.Kind := TRelativeKind.kZonedDateTime;
  Zone := TTimeZone.FromRecord(R);
  Calendar := CalendarOf(R);
  Result.Zoned := MakeZoned(EpochFromText(R, Zone, TIsoDate.CreateWithOverflow(R.Year, R.Month, R.Day,
    TOverflow.kConstrain), TDisambiguation.kCompatible, TOffsetDisambiguation.kReject), Zone, Calendar);
end;

{ how many days it has with its years, months and weeks }
function DaysFrom(const Date: TPlainDate; const Duration: TDateDuration): Int64;
var
  WithoutDays: TDateDuration;
begin
  { without the days, which do not need a calendar }
  WithoutDays := TDateDuration.Create(Duration.Years, Duration.Months, Duration.Weeks, 0);
  Result := Duration.Days;
  if WithoutDays.Sign <> 0 then
    Inc(Result, DateAdd(Date.Calendar, Date.Iso, WithoutDays, TOverflow.kConstrain).ToEpochDays - Date.Iso.ToEpochDays);
end;

function DurationCompare(const One, Two: TDuration; const RelativeTo: TRelativeTo): LongInt;
var
  Largest: TUnit;
  Days1, Days2: Int64;
  Ns1, Ns2: TInt128;
begin
  { all parts are the same }
  if One.Equals(Two) then
    Exit(0);
  Largest := LargerUnit(One.DefaultLargestUnit, Two.DefaultLargestUnit);
  { days may differ in length: when do both end? }
  if (RelativeTo.Kind = TRelativeKind.kZonedDateTime) and IsDateUnit(Largest) then
  begin
    Ns1 := AddToZoned(RelativeTo.Zoned, One.ToInternal, TOverflow.kConstrain);
    Ns2 := AddToZoned(RelativeTo.Zoned, Two.ToInternal, TOverflow.kConstrain);
    Exit(CompareInt128(Ns1, Ns2));
  end;
  Days1 := One.Days;
  Days2 := Two.Days;
  { months differ in length: how many days are they from this date on? }
  if IsCalendarUnit(Largest) then
  begin
    if RelativeTo.Kind <> TRelativeKind.kPlainDate then
      FailRange('Years, months and weeks can be compared only relative to a date.');
    Days1 := DaysFrom(RelativeTo.Date, One.Date);
    Days2 := DaysFrom(RelativeTo.Date, Two.Date);
  end;
  { all other days have 24 hours }
  Result := CompareInt128(One.Time.AddDays(Days1).Ns, Two.Time.AddDays(Days2).Ns);
end;

{ where it ends if it begins with the date, and how long it is then }
function EndFrom(const Date: TPlainDate; const Duration: TDuration; out Start: TIsoDateTime): TIsoDateTime;
var
  Internal: TInternalDuration;
  Days: Int64;
begin
  { its days are now a part of the time }
  Internal := Duration.ToInternalWith24HourDays;
  { whole days of the time are added to the date }
  Result.Time := kMidnight.Add(Internal.Time, Days);
  Result.Date := DateAdd(Date.Calendar, Date.Iso, TDateDuration.Create(Internal.Date.Years, Internal.Date.Months,
    Internal.Date.Weeks, Days), TOverflow.kConstrain);
  Start := TIsoDateTime.Unchecked(Date.Iso, kMidnight);
end;

function DurationRound(const Duration: TDuration; const Options: TRoundingOptions; const RelativeTo: TRelativeTo):
  TDuration;
var
  Resolved: TRoundingOptions;
  Existing: TUnit;
  Start, Finish: TIsoDateTime;
  Internal: TInternalDuration;
  Maximum: LongInt;
begin
  { what is not given is filled in }
  Resolved := Options;
  if Resolved.Increment = 0 then
    Resolved.Increment := 1;
  if Resolved.RoundingMode = TRoundingMode.kNone then
    Resolved.RoundingMode := TRoundingMode.kHalfExpand;
  ValidateUnit(TUnitGroup.kDateTime, Options.SmallestUnit, TUnit.kNone);
  if Resolved.SmallestUnit = TUnit.kNone then
    Resolved.SmallestUnit := TUnit.kNanosecond;
  { no smaller than what the duration already has }
  Existing := Duration.DefaultLargestUnit;
  if Options.LargestUnit in [TUnit.kNone, TUnit.kAuto] then
    Resolved.LargestUnit := LargerUnit(Existing, Resolved.SmallestUnit);
  { one of the two must be given }
  if (Options.LargestUnit = TUnit.kNone) and (Options.SmallestUnit = TUnit.kNone) then
    FailRange('smallestUnit and largestUnit cannot both be None.');
  if Resolved.LargestUnit < Resolved.SmallestUnit then
    FailRange('smallestUnit is larger than largestUnit.');
  Maximum := MaximumRoundingIncrement(Resolved.SmallestUnit);
  if Maximum <> 0 then
    Resolved.ValidateIncrement(Maximum, False);
  { several days at a time cannot be split into months and days }
  if (Resolved.Increment > 1) and (Resolved.LargestUnit <> Resolved.SmallestUnit) and
    IsDateUnit(Resolved.SmallestUnit) then
    FailRange('roundingIncrement > 1 and largest_unit is not smallest_unit and smallest_unit is date');
  case RelativeTo.Kind of
    TRelativeKind.kZonedDateTime:
      begin
        { when it ends in this zone, and how far that is, rounded }
        Internal := RoundedZonedDifference(RelativeTo.Zoned, AddToZoned(RelativeTo.Zoned, Duration.ToInternal,
          TOverflow.kConstrain), Resolved);
        { a day has no fixed length here, so the time is not put into days }
        if IsDateUnit(Resolved.LargestUnit) then
          Resolved.LargestUnit := TUnit.kHour;
      end;
    TRelativeKind.kPlainDate:
      begin
        Finish := EndFrom(RelativeTo.Date, Duration, Start);
        Internal := RoundedDateTimeDifference(Start, Finish, RelativeTo.Date.Calendar, Resolved);
      end;
  else
    { without a date nobody knows how long a month is }
    if IsCalendarUnit(Existing) or IsCalendarUnit(Resolved.LargestUnit) then
      FailRange('largestUnit when rounding Duration was not the largest provided unit');
    TemporalAssert(not IsCalendarUnit(Resolved.SmallestUnit));
    Internal := Duration.ToInternalWith24HourDays;
    if Resolved.SmallestUnit = TUnit.kDay then
      Internal := TInternalDuration.FromDate(TDateDuration.Create(0, 0, 0, Internal.Time.RoundToDays(
        Resolved.Increment, Resolved.RoundingMode)))
    else
      Internal := TInternalDuration.Create(ZeroDateDuration, Internal.Time.Round(Resolved.Length,
        Resolved.RoundingMode));
  end;
  Result := TDuration.FromInternal(Internal, Resolved.LargestUnit);
end;

function DurationTotal(const Duration: TDuration; Unit_: TUnit; const RelativeTo: TRelativeTo): Double;
var
  Start, Finish: TIsoDateTime;
  Other: TInt128;
  Internal: TInternalDuration;
begin
  case RelativeTo.Kind of
    TRelativeKind.kZonedDateTime:
      begin
        { when it ends in this zone }
        Other := AddToZoned(RelativeTo.Zoned, Duration.ToInternal, TOverflow.kConstrain);
        { hours and less have a fixed length }
        if not IsDateUnit(Unit_) then
          Exit(TTimeDuration.Difference(Other, RelativeTo.Zoned.Ns).Total(Unit_));
        Internal := ZonedDifference(RelativeTo.Zoned, Other, Unit_);
        Result := TotalRelativeDuration(Internal, ZonedOrigin(RelativeTo.Zoned), Other, Unit_);
      end;
    TRelativeKind.kPlainDate:
      begin
        Finish := EndFrom(RelativeTo.Date, Duration, Start);
        { nothing at all }
        if Start.Compare(Finish) = 0 then
          Exit(0);
        Start.CheckWithinLimits;
        Finish.CheckWithinLimits;
        Internal := DateTimeDifference(Start, Finish, RelativeTo.Date.Calendar, Unit_);
        if Unit_ = TUnit.kNanosecond then
          Exit(Internal.Time.Ns.ToDouble);
        Result := TotalRelativeDuration(Internal, MakeOrigin(Start, RelativeTo.Date.Calendar), Finish.ToNanoseconds,
          Unit_);
      end;
  else
    { without a date nobody knows how long a month is }
    if IsCalendarUnit(Duration.DefaultLargestUnit) or IsCalendarUnit(Unit_) then
      FailRange('');
    Result := Duration.ToInternalWith24HourDays.Time.Total(Unit_);
  end;
end;

function DurationToText(const Duration: TDuration; const Options: TToStringOptions): ShortString;
var
  Digits: LongInt;
  Resolved: TRoundingOptions;
  Rounded: TDuration;
begin
  { seconds are always written }
  if Options.SmallestUnit in [TUnit.kHour, TUnit.kMinute] then
    FailRange('string rounding options cannot have hour or minute smallest unit.');
  Resolved := Options.Resolve(Digits);
  { the date stays as it is, and only the time is rounded }
  Rounded := Duration;
  if (Resolved.SmallestUnit <> TUnit.kNanosecond) or (Resolved.Increment <> 1) then
    Rounded := TDuration.FromInternal(TInternalDuration.Combine(Duration.Date, Duration.Time.Round(Resolved.Length,
      Resolved.RoundingMode)), LargerUnit(Duration.DefaultLargestUnit, TUnit.kSecond));
  Result := FormatDuration(Rounded, Digits);
end;

end.
