{ icu.calendar_fields - what a calendar and a clock show at a point in time: the year with its era, the month, the day,
  the hour and so on, in the numbers that ICU has for them. After calendar.cpp, gregocal.cpp, islamcal.cpp, astro.cpp,
  cecal.cpp, coptccal.cpp, ethpccal.cpp, japancal.cpp, buddhcal.cpp, taiwncal.cpp and erarules.cpp of ICU 78.3.
  Copyright (c) 1996 and later Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. Unicode
  licence, see THIRD-PARTY.md.
  What is different here:
  - Fields are only read. Nobody sets one to find out which time that is.
  - Most of the arithmetic is that of icu_calendar, which Temporal needs as well. Here is what ICU does otherwise. }
unit icu.calendar_fields;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$Q-}{$R-}

interface

type
  { in the order of kCalendarTypes of icu.calendar }
  TCalendarSystem = (kGregorian, kJapanese, kBuddhist, kRoc, kPersian, kIslamicCivil, kIslamic, kHebrew, kChinese,
    kIndian, kCoptic, kEthiopic, kEthiopicAmeteAlem, kIso8601, kDangi, kIslamicUmalqura, kIslamicTbla, kIslamicRgsa);

  { a zone of icu.timezone, or a fixed distance from UTC }
  TClockZone = record
    { a number of icu.timezone, or kNoZone }
    Zone: LongInt;
    { in milliseconds, if there is no zone }
    Offset: LongInt;
    { how far the clock is ahead at this time. Daylight is what summer time adds }
    procedure Offsets(Time: Int64; out Raw, Daylight: LongInt);
  end;

  TCalendarFields = record
    { milliseconds since 1970 began, in UTC }
    Time: Int64;
    Zone: TClockZone;
    Era: LongInt;
    { in the era. For Chinese ones it is 1 to 60 in a cycle, and the era is the number of the cycle }
    Year: LongInt;
    { counts on through all eras }
    ExtendedYear: LongInt;
    { the Gregorian year in which this one begins }
    RelatedYear: LongInt;
    { from 0 on. In the Hebrew calendar the leap month has 5 }
    Month: LongInt;
    IsLeapMonth: Boolean;
    { the Hebrew year has 13 months }
    IsLeapYear: Boolean;
    Day: LongInt;
    { 1 is Sunday }
    Weekday: LongInt;
    Hour, Minute, Second, Millisecond: LongInt;
  end;

{ by the names of files }
function CalendarSystemOf(const Name: RawByteString): TCalendarSystem;
function CalendarFieldsAt(System_: TCalendarSystem; Time: Int64; const Zone: TClockZone): TCalendarFields;
{ how many eras of the Japanese calendar there are. Others have two at most }
function JapaneseEraCount: LongInt;

implementation

uses
  icu.calendar, icu.timezone, icu.uresbund, icu_calendar;

const
  { of the first of January 1970 }
  kEpochJulianDay = 2440588;
  { the 15th of October 1582 was the first Gregorian day in Rome. ICU's calendars that are built upon the Gregorian one
    count Julian days before }
  kPapalCutover = -141427;

var
  { the days on which Japanese eras begin, as 10000 * year + 100 * month + day }
  JapaneseEras: array of LongInt;

procedure TClockZone.Offsets(Time: Int64; out Raw, Daylight: LongInt);
begin
  if Zone <> kNoZone then
  begin
    GetOffset(Zone, Time, Raw, Daylight);
    Exit;
  end;
  Raw := Offset;
  Daylight := 0;
end;

function CalendarSystemOf(const Name: RawByteString): TCalendarSystem;
begin
  for Result := Low(TCalendarSystem) to High(TCalendarSystem) do
    if kCalendarTypes[Ord(Result)] = Name then
      Exit;
  Result := TCalendarSystem.kGregorian;
end;

{ --- the Gregorian calendar and those that only count its years in another way --- }

{ before 1582 leap years came every four years without any exception }
procedure JulianDateOf(Day: Int64; out Year, Month, DayOfMonth: LongInt);
var
  Days, March: Int64;
begin
  { days since the first of March of the year 0, from which on leap days come last }
  Days := Day + 719470;
  Year := FloorDiv(4 * Days + 3, 1461);
  Days := Days - 365 * Int64(Year) - FloorDiv(Year, 4);
  March := (5 * Days + 2) div 153;
  DayOfMonth := Days - (153 * March + 2) div 5 + 1;
  Month := (March + 2) mod 12;
  if March >= 10 then
    Inc(Year);
end;

procedure LoadJapaneseEras;
var
  Table, Start: TResource;
  I: LongInt;
  Key: RawByteString;
begin
  Table := RootOf(OpenBundle('', 'supplementalData')).Get('calendarData').Get('japanese').Get('eras');
  SetLength(JapaneseEras, Table.Count);
  for I := 0 to High(JapaneseEras) do
  begin
    Str(I, Key);
    Start := Table.Get(Key).Get('start');
    JapaneseEras[I] := Start.IntAt(0) * 10000 + Start.IntAt(1) * 100 + Start.IntAt(2);
  end;
end;

function JapaneseEraCount: LongInt;
begin
  if JapaneseEras = nil then
    LoadJapaneseEras;
  Result := Length(JapaneseEras);
end;

procedure SetJapaneseYear(var F: TCalendarFields);
var
  Date: Int64;
begin
  F.Era := JapaneseEraCount - 1;
  Date := Int64(F.ExtendedYear) * 10000 + (F.Month + 1) * 100 + F.Day;
  while (F.Era > 0) and (JapaneseEras[F.Era] > Date) do
    Dec(F.Era);
  F.Year := F.ExtendedYear - JapaneseEras[F.Era] div 10000 + 1;
end;

procedure SetGregorian(System_: TCalendarSystem; Day: Int64; var F: TCalendarFields);
begin
  if (Day < kPapalCutover) and not (System_ in [TCalendarSystem.kGregorian, TCalendarSystem.kIso8601]) then
    JulianDateOf(Day, F.ExtendedYear, F.Month, F.Day)
  else
    DateOfDay(Day, F.ExtendedYear, F.Month, F.Day);
  F.RelatedYear := F.ExtendedYear;
  F.Era := 0;
  case System_ of
    TCalendarSystem.kJapanese:
      SetJapaneseYear(F);
    TCalendarSystem.kBuddhist:
      F.Year := F.ExtendedYear + 543;
  else
    F.Year := F.ExtendedYear;
    if System_ = TCalendarSystem.kRoc then
      Dec(F.Year, 1911);
    { in the first era years count backwards }
    if F.Year > 0 then
      F.Era := 1
    else
      F.Year := 1 - F.Year;
  end;
end;

{ --- Coptic and Ethiopic years: twelve months of 30 days and a short one --- }

procedure SetCoptic(System_: TCalendarSystem; Day: Int64; var F: TCalendarFields);
const
  kEpochs: array[TCalendarSystem.kCoptic..TCalendarSystem.kEthiopicAmeteAlem] of LongInt = (1824665, 1723856, -285019);
  kRelated: array[TCalendarSystem.kCoptic..TCalendarSystem.kEthiopicAmeteAlem] of LongInt = (284, 8, -5492);
var
  Cycle: Int64;
  Rest, DayOfYear: LongInt;
begin
  Day := Day + kEpochJulianDay - kEpochs[System_];
  Cycle := FloorDiv(Day, 1461);
  Rest := Day - Cycle * 1461;
  F.ExtendedYear := 4 * Cycle + Rest div 365 - Rest div 1460;
  if Rest = 1460 then
    DayOfYear := 365
  else
    DayOfYear := Rest mod 365;
  F.Month := DayOfYear div 30;
  F.Day := DayOfYear mod 30 + 1;
  F.RelatedYear := F.ExtendedYear + kRelated[System_];
  F.Year := F.ExtendedYear;
  F.Era := 0;
  if System_ = TCalendarSystem.kEthiopicAmeteAlem then
    Exit;
  if F.ExtendedYear > 0 then
    F.Era := 1
  else if System_ = TCalendarSystem.kCoptic then
    F.Year := 1 - F.ExtendedYear
  else
    F.Year := F.ExtendedYear + 5500;
end;

{ --- the Islamic calendar by the moon itself --- }

const
  kSynodicMonth = 29.530588853;
  kPi = 3.14159265358979323846;
  kDegree = kPi / 180;
  kTropicalYear = 365.242191;
  { of the first day of the first year }
  kHijraTime = -42521587200000.0;
  kHijraJulianDay = 1948440;

function FloorOf(Value: Double): Double;
begin
  Result := Int(Value);
  if Result > Value then
    Result := Result - 1;
end;

{ between 0 and a full circle }
function InCircle(Angle: Double): Double;
begin
  Result := Angle - kPi * 2 * FloorOf(Angle / (kPi * 2));
end;

function ArcTangent2(Y, X: Double): Double;
begin
  if X > 0 then
    Exit(ArcTan(Y / X));
  if X < 0 then
    if Y >= 0 then
      Exit(ArcTan(Y / X) + kPi)
    else
      Exit(ArcTan(Y / X) - kPi);
  if Y > 0 then
    Exit(kPi / 2);
  if Y < 0 then
    Exit(-kPi / 2);
  Result := 0;
end;

{ moonAge: how far the moon is from new, in degrees between -180 and 180 }
function MoonAge(Time: Double): Double;
const
  kEccentricity = 0.016713;
  kPerigee = 282.768422 * kDegree;
  kInclination = 5.145366 * kDegree;
var
  Day, SunAnomaly, SunLongitude, E, Delta: Double;
  MeanLongitude, MoonAnomaly, Evection, Annual, Longitude, Node: Double;
begin
  Day := (Time + 210866760000000.0) / 86400000 - 2447891.5;
  { getSunLongitude }
  SunAnomaly := InCircle(InCircle(kPi * 2 / kTropicalYear * Day) + 279.403303 * kDegree - kPerigee);
  E := SunAnomaly;
  repeat
    Delta := E - kEccentricity * Sin(E) - SunAnomaly;
    E := E - Delta / (1 - kEccentricity * Cos(E));
  until Abs(Delta) <= 1e-5;
  SunLongitude := InCircle(2 * ArcTan(Sin(E / 2) / Cos(E / 2) * Sqrt((1 + kEccentricity) / (1 - kEccentricity))) +
    kPerigee);
  { getMoonPosition }
  MeanLongitude := InCircle(13.1763966 * kDegree * Day + 318.351648 * kDegree);
  MoonAnomaly := InCircle(MeanLongitude - 0.1114041 * kDegree * Day - 36.340410 * kDegree);
  Evection := 1.2739 * kDegree * Sin(2 * (MeanLongitude - SunLongitude) - MoonAnomaly);
  Annual := 0.1858 * kDegree * Sin(SunAnomaly);
  MoonAnomaly := MoonAnomaly + (Evection - Annual - 0.37 * kDegree * Sin(SunAnomaly));
  Longitude := MeanLongitude + Evection + 6.2886 * kDegree * Sin(MoonAnomaly) - Annual +
    0.214 * kDegree * Sin(2 * MoonAnomaly);
  Longitude := Longitude + 0.6583 * kDegree * Sin(2 * (Longitude - SunLongitude));
  Node := InCircle(318.510107 * kDegree - 0.0529539 * kDegree * Day) - 0.16 * kDegree * Sin(SunAnomaly);
  Longitude := ArcTangent2(Sin(Longitude - Node) * Cos(kInclination), Cos(Longitude - Node)) + Node;
  Result := InCircle(Longitude - SunLongitude) / kDegree;
  if Result > 180 then
    Result := Result - 360;
end;

{ trueMonthStart: the first day on which the moon is past new, by the number of the month since the Hijra }
function MoonMonthStart(Month: LongInt): Int64;
var
  Time: Double;
begin
  Time := kHijraTime + FloorOf(Month * kSynodicMonth) * kMsPerDay;
  if MoonAge(Time) >= 0 then
    repeat
      Time := Time - kMsPerDay
    until MoonAge(Time) < 0
  else
    repeat
      Time := Time + kMsPerDay
    until MoonAge(Time) >= 0;
  Result := FloorDiv(Trunc(Time - kHijraTime), kMsPerDay) + 1;
end;

{ gregoYearFromIslamicStart: 67 Islamic years are about 65 of the sun }
function GregorianYearOfIslamic(Year: LongInt): LongInt;
var
  Shift, Offset: LongInt;
begin
  if Year >= 1397 then
  begin
    Offset := (Year - 1397) mod 67;
    Shift := 2 * ((Year - 1397) div 67) + Ord(Offset >= 33);
  end
  else
  begin
    Offset := -(Year - 1396) mod 67;
    Shift := 2 * ((Year - 1396) div 67 - 1) + Ord(Offset <= 33);
  end;
  Result := Year + 579 - Shift;
end;

procedure SetMoonCalendar(Day: Int64; var F: TCalendarFields);
var
  Days, Start: Int64;
  Month: LongInt;
begin
  Days := Day + kEpochJulianDay - kHijraJulianDay;
  Month := Trunc(FloorOf(Days / kSynodicMonth));
  Start := Trunc(FloorOf(Month * kSynodicMonth));
  if (Days - Start >= 25) and (MoonAge(F.Time) > 0) then
    Inc(Month);
  Start := MoonMonthStart(Month);
  while Start > Days do
  begin
    Dec(Month);
    Start := MoonMonthStart(Month);
  end;
  if Month >= 0 then
    F.Year := Month div 12 + 1
  else
    F.Year := (Month + 1) div 12;
  F.Month := (Month mod 12 + 12) mod 12;
  { for the time before the Hijra ICU counts the days from another month than it has found }
  F.Day := Days - MoonMonthStart(12 * (F.Year - 1) + F.Month) + 1;
  F.Era := 0;
  F.ExtendedYear := F.Year;
  F.RelatedYear := GregorianYearOfIslamic(F.Year);
end;

{ --- all others --- }

procedure SetOther(System_: TCalendarSystem; Day: Int64; var F: TCalendarFields);
var
  Kind: TCalendarKind;
  D: TCalendarDate;
begin
  case System_ of
    TCalendarSystem.kPersian:
      Kind := TCalendarKind.kPersian;
    TCalendarSystem.kIslamicCivil:
      Kind := TCalendarKind.kHijriTabularFriday;
    TCalendarSystem.kIslamicTbla:
      Kind := TCalendarKind.kHijriTabularThursday;
    TCalendarSystem.kIslamicUmalqura:
      Kind := TCalendarKind.kHijriUmmAlQura;
    TCalendarSystem.kHebrew:
      Kind := TCalendarKind.kHebrew;
    TCalendarSystem.kChinese:
      Kind := TCalendarKind.kChinese;
    TCalendarSystem.kDangi:
      Kind := TCalendarKind.kDangi;
  else
    Kind := TCalendarKind.kIndian;
  end;
  D := CalendarDateFromEpochDays(Kind, Day);
  F.Era := 0;
  F.Year := D.Year;
  F.ExtendedYear := D.Year;
  F.Month := D.MonthCode.Number - 1;
  F.Day := D.Day;
  F.IsLeapYear := D.IsInLeapYear;
  case System_ of
    TCalendarSystem.kHebrew:
    begin
      { the leap month is Adar I, which has the number 5, between Shevat with 4 and Adar with 6 }
      if D.MonthCode.IsLeap then
        F.Month := 5
      else if D.MonthCode.Number >= 6 then
        F.Month := D.MonthCode.Number;
      F.RelatedYear := D.Year - 3760;
    end;
    TCalendarSystem.kChinese, TCalendarSystem.kDangi:
    begin
      F.IsLeapMonth := D.MonthCode.IsLeap;
      F.RelatedYear := D.Year;
      { cycles of 60 years began in 2637 before Christ }
      F.Era := FloorDiv(Int64(D.Year) + 2636, 60) + 1;
      F.Year := D.Year + 2636 - 60 * (F.Era - 1) + 1;
    end;
    TCalendarSystem.kPersian:
      F.RelatedYear := D.Year + 622;
    TCalendarSystem.kIndian:
      F.RelatedYear := D.Year + 79;
  else
    F.RelatedYear := GregorianYearOfIslamic(D.Year);
  end;
end;

function CalendarFieldsAt(System_: TCalendarSystem; Time: Int64; const Zone: TClockZone): TCalendarFields;
var
  Raw, Daylight, Rest: LongInt;
  Local, Day: Int64;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Time := Time;
  Result.Zone := Zone;
  Result.Zone.Offsets(Time, Raw, Daylight);
  Local := Time + Raw + Daylight;
  Day := FloorDiv(Local, kMsPerDay);
  Rest := Local - Day * kMsPerDay;
  Result.Hour := Rest div 3600000;
  Result.Minute := Rest div 60000 mod 60;
  Result.Second := Rest div 1000 mod 60;
  Result.Millisecond := Rest mod 1000;
  { 1970 began on a Thursday }
  Result.Weekday := (Day + 4) - 7 * FloorDiv(Day + 4, 7) + 1;
  case System_ of
    TCalendarSystem.kGregorian, TCalendarSystem.kJapanese, TCalendarSystem.kBuddhist, TCalendarSystem.kRoc,
      TCalendarSystem.kIso8601:
      SetGregorian(System_, Day, Result);
    TCalendarSystem.kCoptic, TCalendarSystem.kEthiopic, TCalendarSystem.kEthiopicAmeteAlem:
      SetCoptic(System_, Day, Result);
    TCalendarSystem.kIslamic, TCalendarSystem.kIslamicRgsa:
      SetMoonCalendar(Day, Result);
  else
    SetOther(System_, Day, Result);
  end;
end;

end.
