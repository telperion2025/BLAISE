{ base.time.time_base.inc - TimeBase of base/time/time.h: what all four clocks
  can do. Included once for each of them, with TClock for its name; see
  base.time.time. The record and its end are there. }
{$ifdef INTERFACE_PART}
  private
    { microseconds since this clock's beginning, which is another one for each }
    FUs: Int64;
  public
    { for ever, and since ever }
    class function Max: TClock; static; inline;
    class function Min: TClock; static; inline;
    { only for what is stored somewhere, and for tests }
    class function FromInternalValue(Us: Int64): TClock; static; inline;
    function ToInternalValue: Int64; inline;

    { 0, which stands for "no time yet" }
    function is_null: Boolean; inline;
    { the end of time, and the beginning }
    function is_max: Boolean; inline;
    function is_min: Boolean; inline;
    { one of the two }
    function is_inf: Boolean; inline;

    { how long after this clock's beginning }
    function since_origin: TTimeDelta; inline;
    { The first of the times, Interval apart, that is not before this one. Phase
      is any of them }
    function SnappedToNextTick(Phase: TClock; Interval: TTimeDelta): TClock;

    { A time and how long give a time; two times give how long it is between
      them. What does not fit stops at the end }
    class operator Add(A: TClock; B: TTimeDelta): TClock; inline;
    class operator Add(A: TTimeDelta; B: TClock): TClock; inline;
    class operator Subtract(A: TClock; B: TTimeDelta): TClock; inline;
    class operator Subtract(A, B: TClock): TTimeDelta; inline;
    class operator Equal(A, B: TClock): Boolean; inline;
    class operator NotEqual(A, B: TClock): Boolean; inline;
    class operator LessThan(A, B: TClock): Boolean; inline;
    class operator LessThanOrEqual(A, B: TClock): Boolean; inline;
    class operator GreaterThan(A, B: TClock): Boolean; inline;
    class operator GreaterThanOrEqual(A, B: TClock): Boolean; inline;
{$else}

class function TClock.FromInternalValue(Us: Int64): TClock;
begin
  Result.FUs := Us;
end;

class function TClock.Max: TClock;
begin
  Result.FUs := High(Int64);
end;

class function TClock.Min: TClock;
begin
  Result.FUs := Low(Int64);
end;

function TClock.ToInternalValue: Int64;
begin
  Result := FUs;
end;

function TClock.is_null: Boolean;
begin
  Result := FUs = 0;
end;

function TClock.is_max: Boolean;
begin
  Result := FUs = High(Int64);
end;

function TClock.is_min: Boolean;
begin
  Result := FUs = Low(Int64);
end;

function TClock.is_inf: Boolean;
begin
  Result := is_min or is_max;
end;

function TClock.since_origin: TTimeDelta;
begin
  Result.FDelta := FUs;
end;

function TClock.SnappedToNextTick(Phase: TClock; Interval: TTimeDelta): TClock;
var
  Offset: TTimeDelta;
begin
  { how far it is to Phase, without whole intervals }
  Offset := (Phase - Self) mod Interval;
  { Phase lies in the past, so the rest is one of the interval before: go on to
    the next }
  if not Offset.is_zero and (Phase < Self) then Offset := Offset + Interval;
  Result := Self + Offset;
end;

class operator TClock.Add(A: TClock; B: TTimeDelta): TClock;
begin
  { added as TTimeDelta does, so that "for ever" stays what it is }
  Result.FUs := (A.since_origin + B).FDelta;
end;

class operator TClock.Add(A: TTimeDelta; B: TClock): TClock;
begin
  Result.FUs := (B.since_origin + A).FDelta;
end;

class operator TClock.Subtract(A: TClock; B: TTimeDelta): TClock;
begin
  Result.FUs := (A.since_origin - B).FDelta;
end;

class operator TClock.Subtract(A, B: TClock): TTimeDelta;
begin
  { the bare numbers }
  Result.FDelta := ClampSub(A.FUs, B.FUs);
end;

class operator TClock.Equal(A, B: TClock): Boolean;
begin
  Result := A.FUs = B.FUs;
end;

class operator TClock.NotEqual(A, B: TClock): Boolean;
begin
  Result := A.FUs <> B.FUs;
end;

class operator TClock.LessThan(A, B: TClock): Boolean;
begin
  Result := A.FUs < B.FUs;
end;

class operator TClock.LessThanOrEqual(A, B: TClock): Boolean;
begin
  Result := A.FUs <= B.FUs;
end;

class operator TClock.GreaterThan(A, B: TClock): Boolean;
begin
  Result := A.FUs > B.FUs;
end;

class operator TClock.GreaterThanOrEqual(A, B: TClock): Boolean;
begin
  Result := A.FUs >= B.FUs;
end;
{$endif}
