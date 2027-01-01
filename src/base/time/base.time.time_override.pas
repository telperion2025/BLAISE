{ base.time.time_override - other clocks for a test. Ported from
  base/time/time_override.h and .cc, Chromium 150.0.7871.323. Copyright 2017
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - The functions that a clock can be replaced by, and those that still give the
    real time, are in base.time.time. }
unit base.time.time_override;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.time.time;

type
  { As long as there is one, those of the clocks that are given instead of nil
    give what these functions do. There can only be one, and no other thread
    may use a clock while it is made or freed }
  TScopedTimeClockOverrides = class
  public
    { a clock for which nil is given stays the real one }
    constructor Create(TimeOverride: TTimeNowFunction; TimeTicksOverride: TTimeTicksNowFunction;
      ThreadTicksOverride: TThreadTicksNowFunction; LiveTicksOverride: TLiveTicksNowFunction = nil;
      TimeTicksLowResolutionOverride: TTimeTicksNowFunction = nil);
    { all clocks are the real ones again }
    destructor Destroy; override;
    { is there one now? }
    class function overrides_active: Boolean; static;
  end;

implementation

var
  { is there one? For the whole program }
  OverridesActive: Boolean;

constructor TScopedTimeClockOverrides.Create(TimeOverride: TTimeNowFunction; TimeTicksOverride: TTimeTicksNowFunction;
  ThreadTicksOverride: TThreadTicksNowFunction; LiveTicksOverride: TLiveTicksNowFunction;
  TimeTicksLowResolutionOverride: TTimeTicksNowFunction);
begin
  Assert(not OverridesActive);
  OverridesActive := True;
  { both ways to ask for the time of day get the same one }
  if Assigned(TimeOverride) then
  begin
    g_time_now_function := TimeOverride;
    g_time_now_from_system_time_function := TimeOverride;
  end;
  if Assigned(TimeTicksOverride) then g_time_ticks_now_function := TimeTicksOverride;
  if Assigned(LiveTicksOverride) then g_live_ticks_now_function := LiveTicksOverride;
  if Assigned(ThreadTicksOverride) then g_thread_ticks_now_function := ThreadTicksOverride;
  if Assigned(TimeTicksLowResolutionOverride) then
    g_time_ticks_low_resolution_now_function := TimeTicksLowResolutionOverride;
end;

destructor TScopedTimeClockOverrides.Destroy;
{ not what there was before, but the real ones: there was only one }
begin
  g_time_now_function := TimeNowIgnoringOverride;
  g_time_now_from_system_time_function := TimeNowFromSystemTimeIgnoringOverride;
  g_time_ticks_now_function := TimeTicksNowIgnoringOverride;
  g_live_ticks_now_function := LiveTicksNowIgnoringOverride;
  g_thread_ticks_now_function := ThreadTicksNowIgnoringOverride;
  g_time_ticks_low_resolution_now_function := TimeTicksLowResolutionNowIgnoringOverride;
  OverridesActive := False;
  inherited;
end;

class function TScopedTimeClockOverrides.overrides_active: Boolean;
begin
  Result := OverridesActive;
end;

end.
