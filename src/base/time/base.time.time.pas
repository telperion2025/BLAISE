{ base.time.time - times, and the time between them. Ported from
  base/time/time.h and .cc, time_exploded_posix.cc, time_conversion_posix.cc
  and time_now_posix.cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

    TTimeDelta     how long something takes
    TTime          the time of day. Somebody may set the clock
    TTimeTicks     never goes back: for measuring how long something takes
    TLiveTicks     the same, but stands still while the computer sleeps
    TThreadTicks   how long the processor has worked for this thread

  All are microseconds in 64 bits. What does not fit becomes Max or Min, which
  also stand for "for ever", and stay so whatever is added to them.

  What is different here:
  - TimeBase, the original's template, is the file base.time.time_base.inc.
  - Seconds(2) and Seconds(2.5) are for Int64 and Double; other numbers become
    one of these. `d += x` is `d := d + x`, `%` is `mod`, `<<` is ToString.
  - All systems have what the original has for POSIX, with the functions of
    blaise.time_zone for those of the C library. These always give a time, so
    what the original does when mktime fails is left out, and dates before 1601
    or after 30827 can be exploded on Windows too.
  - Conversions from and to what single systems have for times are left out:
    FILETIME, CFAbsoluteTime and others. So is ticks' GetClock.
  - LowResolutionNow is Now: the system is asked for no other clock.
  - The variables of base/time/time_override.h are here; the class that changes
    them is in base.time.time_override. }
unit base.time.time;

{$mode delphi}{$H+}{$macro on}{$Q-}{$R-}

interface

uses blaise.time_zone;

type
  { struct timespec and struct timeval }
  TTimeSpec_ = record
    tv_sec, tv_nsec: Int64;
  end;
  TTimeVal_ = record
    tv_sec, tv_usec: Int64;
  end;

  TTimeDelta = record
  private
    FDelta: Int64;
    function ToDouble: Double;
  public
    class function Max: TTimeDelta; static; inline;
    class function Min: TTimeDelta; static; inline;
    { the longest that is not for ever }
    class function FiniteMax: TTimeDelta; static; inline;
    class function FiniteMin: TTimeDelta; static; inline;
    class function FromInternalValue(Delta: Int64): TTimeDelta; static; inline;
    class function FromTimeSpec(const T: TTimeSpec_): TTimeDelta; static;
    function ToInternalValue: Int64; inline;
    { 0 for what is less than that }
    function ToTimeSpec: TTimeSpec_;

    function magnitude: TTimeDelta; inline;
    function is_zero: Boolean; inline;
    function is_positive: Boolean; inline;
    function is_negative: Boolean; inline;
    function is_max: Boolean; inline;
    function is_min: Boolean; inline;
    function is_inf: Boolean; inline;

    { how many times a second, if it takes this long }
    function ToHz: Double;
    { These go towards 0, unless their name says otherwise. Those with F have
      what is behind the point too, and infinity }
    function InDays: LongInt;
    function InDaysFloored: LongInt;
    function InHours: LongInt;
    function InMinutes: LongInt;
    function InSecondsF: Double;
    function InSeconds: Int64;
    function InSecondsFloored: Int64;
    function InMillisecondsF: Double;
    function InMilliseconds: Int64;
    function InMillisecondsRoundedUp: Int64;
    function InMicroseconds: Int64; inline;
    function InMicrosecondsF: Double;
    function InNanoseconds: Int64;

    function CeilToMultiple(Interval: TTimeDelta): TTimeDelta;
    function FloorToMultiple(Interval: TTimeDelta): TTimeDelta;
    function RoundToMultiple(Interval: TTimeDelta): TTimeDelta;
    { how often A fits in; A / B is the same with what is behind the point }
    function IntDiv(A: TTimeDelta): Int64;
    { such as 0.5 s }
    function ToString: RawByteString;

    class operator Add(A, B: TTimeDelta): TTimeDelta;
    class operator Subtract(A, B: TTimeDelta): TTimeDelta;
    class operator Negative(A: TTimeDelta): TTimeDelta; inline;
    class operator Multiply(A: TTimeDelta; B: Int64): TTimeDelta; inline;
    class operator Multiply(A: TTimeDelta; B: Double): TTimeDelta; inline;
    class operator Multiply(A: Int64; B: TTimeDelta): TTimeDelta; inline;
    class operator Multiply(A: Double; B: TTimeDelta): TTimeDelta; inline;
    class operator Divide(A: TTimeDelta; B: Int64): TTimeDelta; inline;
    class operator Divide(A: TTimeDelta; B: Double): TTimeDelta; inline;
    class operator Divide(A, B: TTimeDelta): Double;
    class operator Modulus(A, B: TTimeDelta): TTimeDelta;
    class operator Equal(A, B: TTimeDelta): Boolean; inline;
    class operator NotEqual(A, B: TTimeDelta): Boolean; inline;
    class operator LessThan(A, B: TTimeDelta): Boolean; inline;
    class operator LessThanOrEqual(A, B: TTimeDelta): Boolean; inline;
    class operator GreaterThan(A, B: TTimeDelta): Boolean; inline;
    class operator GreaterThanOrEqual(A, B: TTimeDelta): Boolean; inline;
  end;

{$define INTERFACE_PART}
  { microseconds since 1601 began, in UTC, without leap seconds }
  {$define TClock := TTime}
  TTime = record
    {$I base.time.time_base.inc}
  public const
    kHoursPerDay = Int64(24);
    kSecondsPerMinute = Int64(60);
    kMinutesPerHour = Int64(60);
    kSecondsPerHour = kSecondsPerMinute * kMinutesPerHour;
    kMillisecondsPerSecond = Int64(1000);
    kMillisecondsPerDay = kMillisecondsPerSecond * kSecondsPerHour * kHoursPerDay;
    kMicrosecondsPerMillisecond = Int64(1000);
    kMicrosecondsPerSecond = kMicrosecondsPerMillisecond * kMillisecondsPerSecond;
    kMicrosecondsPerMinute = kMicrosecondsPerSecond * kSecondsPerMinute;
    kMicrosecondsPerHour = kMicrosecondsPerMinute * kMinutesPerHour;
    kMicrosecondsPerDay = kMicrosecondsPerHour * kHoursPerDay;
    kMicrosecondsPerWeek = kMicrosecondsPerDay * 7;
    kNanosecondsPerMicrosecond = Int64(1000);
    kNanosecondsPerMillisecond = kNanosecondsPerMicrosecond * kMicrosecondsPerMillisecond;
    kNanosecondsPerSecond = kNanosecondsPerMicrosecond * kMicrosecondsPerSecond;
    { from 1601 to 1970, where Unix begins }
    kTimeTToMicrosecondsOffset = Int64(11644473600000000);
    kExplodedMinYear = Low(LongInt);
    kExplodedMaxYear = High(LongInt);
  public type
    { a time as people write it }
    TExploded = record
      year: LongInt;
      month: LongInt;         { from 1 }
      day_of_week: LongInt;   { from 0, which is Sunday }
      day_of_month: LongInt;
      hour, minute: LongInt;
      second: LongInt;        { up to 60, for a leap second }
      millisecond: LongInt;
      { could there be such a time? Also true for 31 February }
      function HasValidValues: Boolean;
    end;
  private
    procedure Explode(IsLocal: Boolean; out Exploded: TExploded);
    function Midnight(IsLocal: Boolean): TTime;
    function ToRoundedDownMillisecondsSinceUnixEpoch: Int64;
    class function FromExploded(IsLocal: Boolean; const Exploded: TExploded; out Time: TTime): Boolean; static;
    class function FromStringInternal(Text: PAnsiChar; IsLocal: Boolean; var Parsed: TTime): Boolean; static;
    class function FromCheckedMilliseconds(Milliseconds_: Int64; out Time: TTime): Boolean; static;
  public
    class function UnixEpoch: TTime; static; inline;
    class function Now: TTime; static;
    { the same, for who wants to be sure that the system is asked }
    class function NowFromSystemTime: TTime; static;
    class function FromDeltaSinceWindowsEpoch(Delta: TTimeDelta): TTime; static; inline;
    function ToDeltaSinceWindowsEpoch: TTimeDelta; inline;

    { Seconds or milliseconds since 1970 began. 0 is a time that is_null, which
      is 1601, except for FromMillisecondsSinceUnixEpoch }
    class function FromTimeT(Seconds_: Int64): TTime; static;
    function ToTimeT: Int64;
    class function FromSecondsSinceUnixEpoch(Seconds_: Double): TTime; static;
    function InSecondsFSinceUnixEpoch: Double;
    class function FromTimeSpec(const T: TTimeSpec_): TTime; static;
    class function FromTimeVal(const T: TTimeVal_): TTime; static;
    function ToTimeVal: TTimeVal_;
    class function FromMillisecondsSinceUnixEpoch(Milliseconds_: Int64): TTime; overload; static;
    class function FromMillisecondsSinceUnixEpoch(Milliseconds_: Double): TTime; overload; static;
    function InMillisecondsSinceUnixEpoch: Int64;
    function InMillisecondsFSinceUnixEpoch: Double;
    function InMillisecondsFSinceUnixEpochIgnoringNull: Double;

    { False, and a time that is_null, when there is no such time }
    class function FromUTCExploded(const Exploded: TExploded; out Time: TTime): Boolean; static;
    class function FromLocalExploded(const Exploded: TExploded; out Time: TTime): Boolean; static;
    procedure UTCExplode(out Exploded: TExploded);
    procedure LocalExplode(out Exploded: TExploded);

    { A time in one of many ways of writing, such as
      Tue, 15 Nov 1994 12:45:26 GMT. When it has no zone, FromString takes it to
      be the local time and FromUTCString UTC. What it cannot read may give
      False, or nonsense: not for what was not written by a program }
    class function FromString(Text: PAnsiChar; var Parsed: TTime): Boolean; static;
    class function FromUTCString(Text: PAnsiChar; var Parsed: TTime): Boolean; static;

    { when the day began }
    function UTCMidnight: TTime;
    function LocalMidnight: TTime;
    { such as 2008-09-02 09:42:18.000000 UTC }
    function ToString: RawByteString;
  end;

  {$define TClock := TTimeTicks}
  TTimeTicks = record
    {$I base.time.time_base.inc}
  public
    class function Now: TTimeTicks; static;
    class function LowResolutionNow: TTimeTicks; static;
    class function IsHighResolution: Boolean; static;
    class function IsConsistentAcrossProcesses: Boolean; static;
    { what this clock would have shown when 1970 began }
    class function UnixEpoch: TTimeTicks; static;
    { for programs that work together. Once at most, before UnixEpoch }
    class procedure SetSharedUnixEpoch(TicksAtEpoch: TTimeTicks); static;
    function ToString: RawByteString;
  end;

  {$define TClock := TLiveTicks}
  TLiveTicks = record
    {$I base.time.time_base.inc}
  public
    class function Now: TLiveTicks; static;
    function ToString: RawByteString;
  end;

  {$define TClock := TThreadTicks}
  TThreadTicks = record
    {$I base.time.time_base.inc}
  public
    class function IsSupported: Boolean; static;
    class procedure WaitUntilInitialized; static;
    class function Now: TThreadTicks; static;
    function ToString: RawByteString;
  end;
{$undef INTERFACE_PART}

function Days(N: Int64): TTimeDelta; overload; inline;
function Days(N: Double): TTimeDelta; overload; inline;
function Hours(N: Int64): TTimeDelta; overload; inline;
function Hours(N: Double): TTimeDelta; overload; inline;
function Minutes(N: Int64): TTimeDelta; overload; inline;
function Minutes(N: Double): TTimeDelta; overload; inline;
function Seconds(N: Int64): TTimeDelta; overload; inline;
function Seconds(N: Double): TTimeDelta; overload; inline;
function Milliseconds(N: Int64): TTimeDelta; overload; inline;
function Milliseconds(N: Double): TTimeDelta; overload; inline;
function Microseconds(N: Int64): TTimeDelta; overload; inline;
function Microseconds(N: Double): TTimeDelta; overload; inline;
function Nanoseconds(N: Int64): TTimeDelta; overload; inline;
function Nanoseconds(N: Double): TTimeDelta; overload; inline;
{ how long one takes, of so many a second }
function Hertz(N: Int64): TTimeDelta; overload;
function Hertz(N: Double): TTimeDelta; overload;

type
  TTimeNowFunction = function: TTime;
  TTimeTicksNowFunction = function: TTimeTicks;
  TLiveTicksNowFunction = function: TLiveTicks;
  TThreadTicksNowFunction = function: TThreadTicks;

{ namespace subtle: what the clocks show, also while a test has others }
function TimeNowIgnoringOverride: TTime;
function TimeNowFromSystemTimeIgnoringOverride: TTime;
function TimeTicksNowIgnoringOverride: TTimeTicks;
function TimeTicksLowResolutionNowIgnoringOverride: TTimeTicks;
function LiveTicksNowIgnoringOverride: TLiveTicks;
function ThreadTicksNowIgnoringOverride: TThreadTicks;

{ namespace internal }
var
  g_time_now_function: TTimeNowFunction = TimeNowIgnoringOverride;
  g_time_now_from_system_time_function: TTimeNowFunction = TimeNowFromSystemTimeIgnoringOverride;
  g_time_ticks_now_function: TTimeTicksNowFunction = TimeTicksNowIgnoringOverride;
  g_time_ticks_low_resolution_now_function: TTimeTicksNowFunction = TimeTicksLowResolutionNowIgnoringOverride;
  g_live_ticks_now_function: TLiveTicksNowFunction = LiveTicksNowIgnoringOverride;
  g_thread_ticks_now_function: TThreadTicksNowFunction = ThreadTicksNowIgnoringOverride;

implementation

uses SysUtils, Math, base.strings.string_view, base.numerics.clamped_math, base.third_party.nspr.prtime,
  blaise.platform;

{$define TClock := TTime}
{$I base.time.time_base.inc}
{$define TClock := TTimeTicks}
{$I base.time.time_base.inc}
{$define TClock := TLiveTicks}
{$I base.time.time_base.inc}
{$define TClock := TThreadTicks}
{$I base.time.time_base.inc}

{ ---- TTimeDelta ---- }

function Delta(Us: Int64): TTimeDelta; inline;
begin
  Result.FDelta := Us;
end;

function Days(N: Int64): TTimeDelta;
begin
  Result.FDelta := ClampMul(N, TTime.kMicrosecondsPerDay);
end;

function Days(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N * TTime.kMicrosecondsPerDay);
end;

function Hours(N: Int64): TTimeDelta;
begin
  Result.FDelta := ClampMul(N, TTime.kMicrosecondsPerHour);
end;

function Hours(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N * TTime.kMicrosecondsPerHour);
end;

function Minutes(N: Int64): TTimeDelta;
begin
  Result.FDelta := ClampMul(N, TTime.kMicrosecondsPerMinute);
end;

function Minutes(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N * TTime.kMicrosecondsPerMinute);
end;

function Seconds(N: Int64): TTimeDelta;
begin
  Result.FDelta := ClampMul(N, TTime.kMicrosecondsPerSecond);
end;

function Seconds(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N * TTime.kMicrosecondsPerSecond);
end;

function Milliseconds(N: Int64): TTimeDelta;
begin
  Result.FDelta := ClampMul(N, TTime.kMicrosecondsPerMillisecond);
end;

function Milliseconds(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N * TTime.kMicrosecondsPerMillisecond);
end;

function Microseconds(N: Int64): TTimeDelta;
begin
  Result.FDelta := N;
end;

function Microseconds(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N);
end;

function Nanoseconds(N: Int64): TTimeDelta;
begin
  Result.FDelta := N div TTime.kNanosecondsPerMicrosecond;
end;

function Nanoseconds(N: Double): TTimeDelta;
begin
  Result.FDelta := SaturatedInt64(N / TTime.kNanosecondsPerMicrosecond);
end;

function Hertz(N: Int64): TTimeDelta;
begin
  if N = 0 then Result := TTimeDelta.Max
  else Result.FDelta := TTime.kMicrosecondsPerSecond div N;
end;

function Hertz(N: Double): TTimeDelta;
begin
  if N = 0 then Result := TTimeDelta.Max
  else Result.FDelta := SaturatedInt64(TTime.kMicrosecondsPerSecond / N);
end;

class function TTimeDelta.Max: TTimeDelta;
begin
  Result.FDelta := High(Int64);
end;

class function TTimeDelta.Min: TTimeDelta;
begin
  Result.FDelta := Low(Int64);
end;

class function TTimeDelta.FiniteMax: TTimeDelta;
begin
  Result.FDelta := High(Int64) - 1;
end;

class function TTimeDelta.FiniteMin: TTimeDelta;
begin
  Result.FDelta := Low(Int64) + 1;
end;

class function TTimeDelta.FromInternalValue(Delta: Int64): TTimeDelta;
begin
  Result.FDelta := Delta;
end;

class function TTimeDelta.FromTimeSpec(const T: TTimeSpec_): TTimeDelta;
begin
  Result := Seconds(T.tv_sec) + Nanoseconds(T.tv_nsec);
  if Result.is_negative then Result.FDelta := 0;
end;

function TTimeDelta.ToTimeSpec: TTimeSpec_;
begin
  Result := Default(TTimeSpec_);
  if is_negative then Exit;
  Result.tv_sec := InSeconds;
  Result.tv_nsec := FDelta mod TTime.kMicrosecondsPerSecond * TTime.kNanosecondsPerMicrosecond;
end;

function TTimeDelta.ToInternalValue: Int64;
begin
  Result := FDelta;
end;

function TTimeDelta.magnitude: TTimeDelta;
begin
  Result.FDelta := ClampAbs(FDelta);
end;

function TTimeDelta.is_zero: Boolean;
begin
  Result := FDelta = 0;
end;

function TTimeDelta.is_positive: Boolean;
begin
  Result := FDelta > 0;
end;

function TTimeDelta.is_negative: Boolean;
begin
  Result := FDelta < 0;
end;

function TTimeDelta.is_max: Boolean;
begin
  Result := FDelta = High(Int64);
end;

function TTimeDelta.is_min: Boolean;
begin
  Result := FDelta = Low(Int64);
end;

function TTimeDelta.is_inf: Boolean;
begin
  Result := is_min or is_max;
end;

function TTimeDelta.ToDouble: Double;
begin
  if not is_inf then Result := FDelta
  else if FDelta < 0 then Result := NegInfinity
  else Result := Infinity;
end;

function TTimeDelta.ToHz: Double;
begin
  Result := Seconds(1) / Self;
end;

function TTimeDelta.InDays: LongInt;
begin
  if not is_inf then Result := FDelta div TTime.kMicrosecondsPerDay
  else if FDelta < 0 then Result := Low(LongInt)
  else Result := High(LongInt);
end;

function TTimeDelta.InDaysFloored: LongInt;
begin
  Result := InDays;
  if not is_inf and (Result * TTime.kMicrosecondsPerDay > FDelta) then Dec(Result);
end;

function TTimeDelta.InHours: LongInt;
begin
  Result := SaturatedInt(FDelta div TTime.kMicrosecondsPerHour);
end;

function TTimeDelta.InMinutes: LongInt;
begin
  Result := SaturatedInt(FDelta div TTime.kMicrosecondsPerMinute);
end;

function TTimeDelta.InSecondsF: Double;
begin
  Result := ToDouble / TTime.kMicrosecondsPerSecond;
end;

function TTimeDelta.InSeconds: Int64;
begin
  if is_inf then Result := FDelta else Result := FDelta div TTime.kMicrosecondsPerSecond;
end;

function TTimeDelta.InSecondsFloored: Int64;
begin
  Result := InSeconds;
  if not is_inf and (Result * TTime.kMicrosecondsPerSecond > FDelta) then Dec(Result);
end;

function TTimeDelta.InMillisecondsF: Double;
begin
  Result := ToDouble / TTime.kMicrosecondsPerMillisecond;
end;

function TTimeDelta.InMilliseconds: Int64;
begin
  if is_inf then Result := FDelta else Result := FDelta div TTime.kMicrosecondsPerMillisecond;
end;

function TTimeDelta.InMillisecondsRoundedUp: Int64;
begin
  Result := InMilliseconds;
  if not is_inf and (FDelta > Result * TTime.kMicrosecondsPerMillisecond) then Inc(Result);
end;

function TTimeDelta.InMicroseconds: Int64;
begin
  Result := FDelta;
end;

function TTimeDelta.InMicrosecondsF: Double;
begin
  Result := ToDouble;
end;

function TTimeDelta.InNanoseconds: Int64;
begin
  Result := ClampMul(FDelta, TTime.kNanosecondsPerMicrosecond);
end;

function TTimeDelta.CeilToMultiple(Interval: TTimeDelta): TTimeDelta;
var
  Remainder: TTimeDelta;
begin
  if is_inf or Interval.is_zero then Exit(Self);
  Remainder := Self mod Interval;
  if FDelta < 0 then Result := Self - Remainder
  else if Remainder.is_zero then Result := Self
  else Result := Self - Remainder + Interval.magnitude;
end;

function TTimeDelta.FloorToMultiple(Interval: TTimeDelta): TTimeDelta;
var
  Remainder: TTimeDelta;
begin
  if is_inf or Interval.is_zero then Exit(Self);
  Remainder := Self mod Interval;
  if FDelta >= 0 then Result := Self - Remainder
  else if Remainder.is_zero then Result := Self
  else Result := Self - Remainder - Interval.magnitude;
end;

function TTimeDelta.RoundToMultiple(Interval: TTimeDelta): TTimeDelta;
var
  Half: TTimeDelta;
begin
  if is_inf or Interval.is_zero then Exit(Self);
  if Interval.is_inf then Exit(Delta(0));
  Half := Interval.magnitude / 2;
  if FDelta < 0 then Result := (Self - Half).CeilToMultiple(Interval)
  else Result := (Self + Half).FloorToMultiple(Interval);
end;

function TTimeDelta.IntDiv(A: TTimeDelta): Int64;
begin
  if not is_inf and not A.is_zero then Exit(ClampDiv(FDelta, A.FDelta));
  { 0 / 0 and infinity / infinity are nothing at all }
  CHECK(not is_zero or not A.is_zero);
  CHECK(not is_inf or not A.is_inf);
  if (FDelta < 0) = (A.FDelta < 0) then Result := High(Int64) else Result := Low(Int64);
end;

{ as C++'s streams write it: six digits }
function SixDigits(Value: Double): RawByteString;
var
  S: ShortString;
  Exponent, Code: LongInt;
begin
  if Value = Infinity then Exit('inf');
  if Value = NegInfinity then Exit('-inf');
  if Value = 0 then Exit('0');
  { -1.23457E+006, with a blank for no sign }
  Str(Value: 13, S);
  Val(Copy(S, Pos('E', S) + 1, 255), Exponent, Code);
  if (Exponent < -4) or (Exponent >= 6) then SetLength(S, Pos('E', S) - 1)
  else Str(Value: 0: 5 - Exponent, S);
  if Pos('.', S) > 0 then
  begin
    while S[Length(S)] = '0' do SetLength(S, Length(S) - 1);
    if S[Length(S)] = '.' then SetLength(S, Length(S) - 1);
  end;
  Result := TrimLeft(S);
  if Exponent < -4 then Result := Result + 'e-' + Format('%.2d', [-Exponent])
  else if Exponent >= 6 then Result := Result + 'e+' + Format('%.2d', [Exponent]);
end;

function TTimeDelta.ToString: RawByteString;
begin
  Result := SixDigits(InSecondsF) + ' s';
end;

class operator TTimeDelta.Add(A, B: TTimeDelta): TTimeDelta;
begin
  if not B.is_inf then Exit(Delta(ClampAdd(A.FDelta, B.FDelta)));
  { for ever and minus for ever have no sum }
  CHECK(not A.is_inf or (A.FDelta = B.FDelta));
  Result := B;
end;

class operator TTimeDelta.Subtract(A, B: TTimeDelta): TTimeDelta;
begin
  if not B.is_inf then Exit(Delta(ClampSub(A.FDelta, B.FDelta)));
  CHECK(A.FDelta <> B.FDelta);
  if B.FDelta < 0 then Result := Max else Result := Min;
end;

class operator TTimeDelta.Negative(A: TTimeDelta): TTimeDelta;
begin
  if A.is_max then Result := Min
  else if A.is_min then Result := Max
  else Result.FDelta := -A.FDelta;
end;

class operator TTimeDelta.Multiply(A: TTimeDelta; B: Int64): TTimeDelta;
begin
  Result.FDelta := ClampMul(A.FDelta, B);
end;

class operator TTimeDelta.Multiply(A: TTimeDelta; B: Double): TTimeDelta;
begin
  Result.FDelta := ClampMul(A.FDelta, B);
end;

class operator TTimeDelta.Multiply(A: Int64; B: TTimeDelta): TTimeDelta;
begin
  Result.FDelta := ClampMul(B.FDelta, A);
end;

class operator TTimeDelta.Multiply(A: Double; B: TTimeDelta): TTimeDelta;
begin
  Result.FDelta := ClampMul(B.FDelta, A);
end;

class operator TTimeDelta.Divide(A: TTimeDelta; B: Int64): TTimeDelta;
begin
  Result.FDelta := ClampDiv(A.FDelta, B);
end;

class operator TTimeDelta.Divide(A: TTimeDelta; B: Double): TTimeDelta;
begin
  Result.FDelta := ClampDiv(A.FDelta, B);
end;

class operator TTimeDelta.Divide(A, B: TTimeDelta): Double;
begin
  CHECK(not A.is_zero or not B.is_zero);
  CHECK(not A.is_inf or not B.is_inf);
  Result := A.ToDouble / B.ToDouble;
end;

class operator TTimeDelta.Modulus(A, B: TTimeDelta): TTimeDelta;
begin
  if A.is_inf or B.is_zero or B.is_inf then Result := A
  else Result.FDelta := ClampMod(A.FDelta, B.FDelta);
end;

class operator TTimeDelta.Equal(A, B: TTimeDelta): Boolean;
begin
  Result := A.FDelta = B.FDelta;
end;

class operator TTimeDelta.NotEqual(A, B: TTimeDelta): Boolean;
begin
  Result := A.FDelta <> B.FDelta;
end;

class operator TTimeDelta.LessThan(A, B: TTimeDelta): Boolean;
begin
  Result := A.FDelta < B.FDelta;
end;

class operator TTimeDelta.LessThanOrEqual(A, B: TTimeDelta): Boolean;
begin
  Result := A.FDelta <= B.FDelta;
end;

class operator TTimeDelta.GreaterThan(A, B: TTimeDelta): Boolean;
begin
  Result := A.FDelta > B.FDelta;
end;

class operator TTimeDelta.GreaterThanOrEqual(A, B: TTimeDelta): Boolean;
begin
  Result := A.FDelta >= B.FDelta;
end;

{ ---- TTime ---- }

function TTime.TExploded.HasValidValues: Boolean;
begin
  Result := (1 <= month) and (month <= 12) and (0 <= day_of_week) and (day_of_week <= 6) and (1 <= day_of_month)
    and (day_of_month <= 31) and (0 <= hour) and (hour <= 23) and (0 <= minute) and (minute <= 59) and (0 <= second)
    and (second <= 60) and (0 <= millisecond) and (millisecond <= 999);
end;

class function TTime.UnixEpoch: TTime;
begin
  Result.FUs := kTimeTToMicrosecondsOffset;
end;

class function TTime.Now: TTime;
begin
  Result := g_time_now_function();
end;

class function TTime.NowFromSystemTime: TTime;
begin
  Result := g_time_now_from_system_time_function();
end;

class function TTime.FromDeltaSinceWindowsEpoch(Delta: TTimeDelta): TTime;
begin
  Result.FUs := Delta.FDelta;
end;

function TTime.ToDeltaSinceWindowsEpoch: TTimeDelta;
begin
  Result.FDelta := FUs;
end;

class function TTime.FromTimeT(Seconds_: Int64): TTime;
begin
  if Seconds_ = 0 then Result.FUs := 0
  else if Seconds_ = High(Int64) then Result := Max
  else Result := UnixEpoch + Seconds(Seconds_);
end;

function TTime.ToTimeT: Int64;
begin
  if is_null or is_inf then Result := FUs
  else Result := (Self - UnixEpoch).InSecondsFloored;
end;

class function TTime.FromSecondsSinceUnixEpoch(Seconds_: Double): TTime;
begin
  if (Seconds_ = 0) or IsNan(Seconds_) then Result.FUs := 0
  else Result := UnixEpoch + Seconds(Seconds_);
end;

function TTime.InSecondsFSinceUnixEpoch: Double;
begin
  if is_null then Result := 0
  else if is_max then Result := Infinity
  else if is_min then Result := NegInfinity
  else Result := (Self - UnixEpoch).InSecondsF;
end;

class function TTime.FromTimeSpec(const T: TTimeSpec_): TTime;
begin
  Result := FromSecondsSinceUnixEpoch(T.tv_sec + T.tv_nsec / kNanosecondsPerSecond);
end;

class function TTime.FromTimeVal(const T: TTimeVal_): TTime;
begin
  Assert((T.tv_usec >= 0) and (T.tv_usec < kMicrosecondsPerSecond));
  if (T.tv_sec = High(Int64)) and (T.tv_usec = kMicrosecondsPerSecond - 1) then Result := Max
  else Result := UnixEpoch + Seconds(T.tv_sec) + Microseconds(T.tv_usec);
end;

function TTime.ToTimeVal: TTimeVal_;
var
  Us: Int64;
begin
  Result.tv_sec := 0;
  Result.tv_usec := 0;
  if is_null then Exit;
  if is_max then
  begin
    Result.tv_sec := High(Int64);
    Result.tv_usec := kMicrosecondsPerSecond - 1;
    Exit;
  end;
  Us := FUs - kTimeTToMicrosecondsOffset;
  Result.tv_sec := Us div kMicrosecondsPerSecond;
  Result.tv_usec := Us mod kMicrosecondsPerSecond;
end;

class function TTime.FromMillisecondsSinceUnixEpoch(Milliseconds_: Int64): TTime;
begin
  Result := UnixEpoch + Milliseconds(Milliseconds_);
end;

class function TTime.FromMillisecondsSinceUnixEpoch(Milliseconds_: Double): TTime;
begin
  if IsNan(Milliseconds_) then Result.FUs := 0
  else Result := UnixEpoch + Milliseconds(Milliseconds_);
end;

function TTime.InMillisecondsSinceUnixEpoch: Int64;
begin
  if is_null or is_inf then Result := FUs
  else Result := (Self - UnixEpoch).InMilliseconds;
end;

function TTime.InMillisecondsFSinceUnixEpoch: Double;
begin
  if is_null then Result := 0 else Result := InMillisecondsFSinceUnixEpochIgnoringNull;
end;

function TTime.InMillisecondsFSinceUnixEpochIgnoringNull: Double;
begin
  if is_max then Result := Infinity
  else if is_min then Result := NegInfinity
  else Result := (Self - UnixEpoch).InMillisecondsF;
end;

{ towards the past. It cannot overflow }
function TTime.ToRoundedDownMillisecondsSinceUnixEpoch: Int64;
begin
  Result := FUs div kMicrosecondsPerMillisecond - kTimeTToMicrosecondsOffset div kMicrosecondsPerMillisecond;
  if FUs mod kMicrosecondsPerMillisecond < 0 then Dec(Result);
end;

class function TTime.FromCheckedMilliseconds(Milliseconds_: Int64; out Time: TTime): Boolean;
var
  Us: Int64;
begin
  Time.FUs := 0;
  Us := ClampMul(Milliseconds_, kMicrosecondsPerMillisecond);
  if Us div kMicrosecondsPerMillisecond <> Milliseconds_ then Exit(False);
  if Us > High(Int64) - kTimeTToMicrosecondsOffset then Exit(False);
  Time.FUs := Us + kTimeTToMicrosecondsOffset;
  Result := True;
end;

procedure TTime.Explode(IsLocal: Boolean; out Exploded: TExploded);
var
  Milliseconds_, Seconds_, Millisecond: Int64;
  T: Ttm;
begin
  Milliseconds_ := ToRoundedDownMillisecondsSinceUnixEpoch;
  Seconds_ := Milliseconds_ div kMillisecondsPerSecond;
  Millisecond := Milliseconds_ mod kMillisecondsPerSecond;
  if Millisecond < 0 then
  begin
    Dec(Seconds_);
    Inc(Millisecond, kMillisecondsPerSecond);
  end;
  if IsLocal then localtime_r(Seconds_, T) else gmtime_r(Seconds_, T);
  Exploded.year := T.tm_year + 1900;
  Exploded.month := T.tm_mon + 1;
  Exploded.day_of_week := T.tm_wday;
  Exploded.day_of_month := T.tm_mday;
  Exploded.hour := T.tm_hour;
  Exploded.minute := T.tm_min;
  Exploded.second := T.tm_sec;
  Exploded.millisecond := Millisecond;
end;

class function TTime.FromExploded(IsLocal: Boolean; const Exploded: TExploded; out Time: TTime): Boolean;
var
  T: Ttm;
  Seconds_, Milliseconds_: Int64;
  Converted: TTime;
  Again: TExploded;
begin
  Time.FUs := 0;
  if (Exploded.month = Low(LongInt)) or (Exploded.year < Low(LongInt) + 1900) then Exit(False);
  T := Default(Ttm);
  T.tm_sec := Exploded.second;
  T.tm_min := Exploded.minute;
  T.tm_hour := Exploded.hour;
  T.tm_mday := Exploded.day_of_month;
  T.tm_mon := Exploded.month - 1;
  T.tm_year := Exploded.year - 1900;
  if IsLocal then Seconds_ := mktime(T) else Seconds_ := timegm(T);

  Milliseconds_ := ClampMul(Seconds_, kMillisecondsPerSecond);
  if Milliseconds_ div kMillisecondsPerSecond <> Seconds_ then Exit(False);
  Milliseconds_ := ClampAdd(Milliseconds_, Exploded.millisecond);
  if not FromCheckedMilliseconds(Milliseconds_, Converted) then Exit(False);

  { the 31st of a month with 30 days has become the 1st of the next }
  Converted.Explode(IsLocal, Again);
  Result := (Again.year = Exploded.year) and (Again.month = Exploded.month)
    and (Again.day_of_month = Exploded.day_of_month) and (Again.hour = Exploded.hour)
    and (Again.minute = Exploded.minute) and (Again.second = Exploded.second)
    and (Again.millisecond = Exploded.millisecond);
  if Result then Time := Converted;
end;

class function TTime.FromUTCExploded(const Exploded: TExploded; out Time: TTime): Boolean;
begin
  Result := FromExploded(False, Exploded, Time);
end;

class function TTime.FromLocalExploded(const Exploded: TExploded; out Time: TTime): Boolean;
begin
  Result := FromExploded(True, Exploded, Time);
end;

procedure TTime.UTCExplode(out Exploded: TExploded);
begin
  Explode(False, Exploded);
end;

procedure TTime.LocalExplode(out Exploded: TExploded);
begin
  Explode(True, Exploded);
end;

function TTime.Midnight(IsLocal: Boolean): TTime;
var
  Exploded: TExploded;
  Good: Boolean;
begin
  Explode(IsLocal, Exploded);
  Exploded.hour := 0;
  Exploded.minute := 0;
  Exploded.second := 0;
  Exploded.millisecond := 0;
  if FromExploded(IsLocal, Exploded, Result) then Exit;
  { In some countries clocks are put forward at midnight. Then the day begins
    at one }
  Assert(IsLocal);
  Exploded.hour := 1;
  Good := FromExploded(IsLocal, Exploded, Result);
  Assert(Good);
end;

function TTime.UTCMidnight: TTime;
begin
  Result := Midnight(False);
end;

function TTime.LocalMidnight: TTime;
begin
  Result := Midnight(True);
end;

class function TTime.FromStringInternal(Text: PAnsiChar; IsLocal: Boolean; var Parsed: TTime): Boolean;
var
  Time: PRTime;
begin
  Assert(Text <> nil);
  if Text^ = #0 then Exit(False);
  Result := PR_ParseTimeString(Text, not IsLocal, Time);
  if Result then Parsed := UnixEpoch + Microseconds(Time);
end;

class function TTime.FromString(Text: PAnsiChar; var Parsed: TTime): Boolean;
begin
  Result := FromStringInternal(Text, True, Parsed);
end;

class function TTime.FromUTCString(Text: PAnsiChar; var Parsed: TTime): Boolean;
begin
  Result := FromStringInternal(Text, False, Parsed);
end;

function TTime.ToString: RawByteString;
var
  E: TExploded;
begin
  UTCExplode(E);
  Result := Format('%.4d-%.2d-%.2d %.2d:%.2d:%.2d.%.6d UTC', [E.year, E.month, E.day_of_month, E.hour, E.minute,
    E.second, FUs mod kMicrosecondsPerSecond]);
end;

{ ---- the clocks ---- }

var
  { at 0 until somebody sets or asks for it }
  g_time_ticks_at_unix_epoch: TTimeTicks;

class function TTimeTicks.Now: TTimeTicks;
begin
  Result := g_time_ticks_now_function();
end;

class function TTimeTicks.LowResolutionNow: TTimeTicks;
begin
  Result := g_time_ticks_low_resolution_now_function();
end;

class function TTimeTicks.IsHighResolution: Boolean;
begin
  Result := True;
end;

class function TTimeTicks.IsConsistentAcrossProcesses: Boolean;
begin
  Result := True;
end;

class procedure TTimeTicks.SetSharedUnixEpoch(TicksAtEpoch: TTimeTicks);
begin
  Assert(g_time_ticks_at_unix_epoch.is_null);
  g_time_ticks_at_unix_epoch := TicksAtEpoch;
end;

class function TTimeTicks.UnixEpoch: TTimeTicks;
var
  Epoch: TTimeTicks;
begin
  if g_time_ticks_at_unix_epoch.is_null then
  begin
    { when two threads come here at once, both get what the first has found }
    Epoch := TimeTicksNowIgnoringOverride - (TimeNowIgnoringOverride - TTime.UnixEpoch);
    InterlockedCompareExchange64(g_time_ticks_at_unix_epoch.FUs, Epoch.FUs, 0);
  end;
  Result := g_time_ticks_at_unix_epoch;
end;

function TTimeTicks.ToString: RawByteString;
begin
  Result := IntToStr(FUs) + ' bogo-microseconds';
end;

class function TLiveTicks.Now: TLiveTicks;
begin
  Result := g_live_ticks_now_function();
end;

function TLiveTicks.ToString: RawByteString;
begin
  Result := IntToStr(FUs) + ' bogo-live-microseconds';
end;

class function TThreadTicks.IsSupported: Boolean;
begin
  Result := True;
end;

class procedure TThreadTicks.WaitUntilInitialized;
begin
end;

class function TThreadTicks.Now: TThreadTicks;
begin
  Result := g_thread_ticks_now_function();
end;

function TThreadTicks.ToString: RawByteString;
begin
  Result := IntToStr(FUs) + ' bogo-thread-microseconds';
end;

function TimeNowIgnoringOverride: TTime;
begin
  Result.FUs := PlatformTimeOfDay + TTime.kTimeTToMicrosecondsOffset;
end;

function TimeNowFromSystemTimeIgnoringOverride: TTime;
begin
  Result := TimeNowIgnoringOverride;
end;

function TimeTicksNowIgnoringOverride: TTimeTicks;
begin
  Result.FUs := PlatformMicros;
end;

function TimeTicksLowResolutionNowIgnoringOverride: TTimeTicks;
begin
  Result := TimeTicksNowIgnoringOverride;
end;

function LiveTicksNowIgnoringOverride: TLiveTicks;
begin
  Result.FUs := TTimeTicks.Now.FUs;
end;

function ThreadTicksNowIgnoringOverride: TThreadTicks;
begin
  Result.FUs := PlatformThreadMicros;
end;

end.
