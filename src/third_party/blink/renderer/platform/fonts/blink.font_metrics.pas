{ blink.font_metrics - how high the lines of a font are, and how high it goes
  above and below where the letters stand. After Chromium 150's
  third_party/blink/renderer/platform/fonts/font_metrics.cc, font_height.cc and
  font_baseline.h. Copyright (C) 2005, 2008, 2010 Apple Inc., 2011-2025 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - AscentDescentWithHacks is in blink.simple_font_data. }
unit blink.font_metrics;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses blink.optional, blink.layout_unit;

type
  TFontBaseline = (kAlphabeticBaseline, kCentralBaseline, kTextUnderBaseline, kIdeographicUnderBaseline,
    kXMiddleBaseline, kMathBaseline, kHangingBaseline, kTextOverBaseline);

  { how much of a line is above its baseline, and how much below }
  TFontHeight = record
    Ascent, Descent: TLayoutUnit;
    class function Create(const AnAscent, ADescent: TLayoutUnit): TFontHeight; static; inline;
    { nothing: to begin with, before Unite }
    class function Empty: TFontHeight; static;
    function IsEmpty: Boolean; inline;
    function LineHeight: TLayoutUnit; inline;
    function Contains(const Other: TFontHeight): Boolean;
    procedure AddLeading(const LeadingSpace: TFontHeight);
    procedure Move(const Delta: TLayoutUnit);
    procedure Unite(const Other: TFontHeight);
    class operator Add(const A, B: TFontHeight): TFontHeight;
    class operator Equal(const A, B: TFontHeight): Boolean;
    class operator NotEqual(const A, B: TFontHeight): Boolean;
  end;

  TFontMetrics = record
  private
    FFloatAscent, FFloatDescent, FLineGap, FLineSpacing, FXHeight, FZeroWidth: Single;
    FAscent, FDescent: LongInt;
    FHasXHeight, FHasZeroWidth: Boolean;
    procedure SetAscent(Value: Single);
    procedure SetDescent(Value: Single);
    procedure SetXHeight(Value: Single);
    procedure SetZeroWidth(Value: Single);
  public
    CapHeight: Single;
    { below the baseline }
    UnderlineThickness, UnderlinePosition: TOptional<Single>;
    { from the font's own table, above the alphabetic one }
    IdeographicBaseline, AlphabeticBaseline, HangingBaseline: TOptional<Single>;
    procedure Reset;
    { from the top to the baseline }
    function FloatAscentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean = False): Single;
    function FloatDescentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean = False): Single;
    function FloatHeight: Single; inline;
    function AscentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean = False): LongInt;
    function DescentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean = False): LongInt;
    function Height: LongInt; inline;
    { Value counts from From upwards, the result from To_ }
    function ConvertBaseline(Value: Single; To_: TFontBaseline; From: TFontBaseline = kAlphabeticBaseline): Single;
    function Alphabetic(Baseline: TFontBaseline): Single;
    function CapHeightTo(Baseline: TFontBaseline): Single;
    function XHeightTo(Baseline: TFontBaseline): Single;
    function LineGap: LongInt;
    function LineSpacing: LongInt;
    procedure SetLineGap(Value: Single);
    procedure SetLineSpacing(Value: Single);
    { False: XHeight is only a guess }
    function HasXHeight: Boolean;
    procedure SetHasXHeight(Value: Boolean);
    function FixedAscent(Baseline: TFontBaseline = kAlphabeticBaseline): TLayoutUnit;
    function FixedDescent(Baseline: TFontBaseline = kAlphabeticBaseline): TLayoutUnit;
    function FixedAlphabetic(Baseline: TFontBaseline): TLayoutUnit;
    function FixedCapHeight(Baseline: TFontBaseline): TLayoutUnit;
    function FixedXHeight(Baseline: TFontBaseline): TLayoutUnit;
    function FixedLineSpacing: TLayoutUnit;
    function GetFloatFontHeight(Baseline: TFontBaseline): TFontHeight;
    function GetFontHeight(Baseline: TFontBaseline = kAlphabeticBaseline): TFontHeight;
    property FloatAscent: Single read FFloatAscent write SetAscent;
    property FloatDescent: Single read FFloatDescent write SetDescent;
    property Ascent: LongInt read FAscent;
    property Descent: LongInt read FDescent;
    property XHeight: Single read FXHeight write SetXHeight;
    { of the digit 0, which is what ch is }
    property ZeroWidth: Single read FZeroWidth write SetZeroWidth;
    property HasZeroWidth: Boolean read FHasZeroWidth write FHasZeroWidth;
  end;

{ to the nearest, and halves away from 0, as in C }
function LRoundF(Value: Single): LongInt;

implementation

{ C rounds away from zero, Pascal to even numbers; the results must be
  Chromium's }
function LRoundF(Value: Single): LongInt;
begin
  if Value < 0 then Result := -Trunc(Double(0.5) - Value)
  else Result := Trunc(Value + Double(0.5));
end;

{ TFontHeight }

class function TFontHeight.Create(const AnAscent, ADescent: TLayoutUnit): TFontHeight;
begin
  Result.Ascent := AnAscent;
  Result.Descent := ADescent;
end;

{ the smallest numbers, so that the first real height wins in Unite }
class function TFontHeight.Empty: TFontHeight;
begin
  Result.Ascent := TLayoutUnit.Min;
  Result.Descent := TLayoutUnit.Min;
end;

function TFontHeight.IsEmpty: Boolean;
begin
  Result := (Ascent = TLayoutUnit.Min) and (Descent = TLayoutUnit.Min);
end;

function TFontHeight.LineHeight: TLayoutUnit;
begin
  Result := Ascent + Descent;
end;

function TFontHeight.Contains(const Other: TFontHeight): Boolean;
begin
  Result := (Other.Ascent <= Ascent) and (Other.Descent <= Descent);
end;

{ half of what line-height adds goes above and half below }
procedure TFontHeight.AddLeading(const LeadingSpace: TFontHeight);
begin
  Ascent := Ascent + LeadingSpace.Ascent;
  Descent := Descent + LeadingSpace.Descent;
end;

{ downwards by Delta: less above and more below }
procedure TFontHeight.Move(const Delta: TLayoutUnit);
begin
  Ascent := Ascent - Delta;
  Descent := Descent + Delta;
end;

{ the height that has room for both }
procedure TFontHeight.Unite(const Other: TFontHeight);
begin
  Ascent := MaxLayoutUnit(Ascent, Other.Ascent);
  Descent := MaxLayoutUnit(Descent, Other.Descent);
end;

class operator TFontHeight.Add(const A, B: TFontHeight): TFontHeight;
begin
  Result.Ascent := A.Ascent + B.Ascent;
  Result.Descent := A.Descent + B.Descent;
end;

class operator TFontHeight.Equal(const A, B: TFontHeight): Boolean;
begin
  Result := (A.Ascent = B.Ascent) and (A.Descent = B.Descent);
end;

class operator TFontHeight.NotEqual(const A, B: TFontHeight): Boolean;
begin
  Result := not (A = B);
end;

{ TFontMetrics }

{ all measures as if there was no font }
procedure TFontMetrics.Reset;
begin
  Self := Default(TFontMetrics);
end;

{ lines stand on whole pixels, so the rounded number is kept beside the exact
  one }
procedure TFontMetrics.SetAscent(Value: Single);
begin
  FFloatAscent := Value;
  FAscent := LRoundF(Value);
end;

procedure TFontMetrics.SetDescent(Value: Single);
begin
  FFloatDescent := Value;
  FDescent := LRoundF(Value);
end;

{ a value that is set is a measured one }
procedure TFontMetrics.SetXHeight(Value: Single);
begin
  FXHeight := Value;
  FHasXHeight := True;
end;

procedure TFontMetrics.SetZeroWidth(Value: Single);
begin
  FZeroWidth := Value;
  FHasZeroWidth := True;
end;

{ how far each of the baselines is from the top of the letters }
function TFontMetrics.FloatAscentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean): Single;
begin
  case Baseline of
    kAlphabeticBaseline: Result := FFloatAscent;
    { in the middle of the height, for vertical text }
    kCentralBaseline: Result := FloatHeight / 2;
    kTextUnderBaseline: Result := FloatHeight;
    { fonts for Chinese say where it is; without that it is the bottom }
    kIdeographicUnderBaseline:
      if ApplyBaselineTable and IdeographicBaseline.HasValue then Result := FFloatAscent - IdeographicBaseline.Value
      else Result := FloatHeight;
    { in the middle of the small letters }
    kXMiddleBaseline: Result := FFloatAscent - FXHeight / 2;
    kMathBaseline: Result := FFloatAscent * Single(0.5);
    { where the letters of Indian scripts hang from }
    kHangingBaseline:
      if ApplyBaselineTable and HangingBaseline.HasValue then Result := FFloatAscent - HangingBaseline.Value
      else Result := FFloatAscent * Single(0.2);
    else Result := 0;
  end;
end;

{ the rest of the height, whatever the ascent was }
function TFontMetrics.FloatDescentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean): Single;
begin
  if Baseline = kAlphabeticBaseline then Result := FFloatDescent
  else Result := FloatHeight - FloatAscentTo(Baseline, ApplyBaselineTable);
end;

function TFontMetrics.FloatHeight: Single;
begin
  Result := FFloatAscent + FFloatDescent;
end;

{ the same in whole pixels, rounded in the same places as the original }
function TFontMetrics.AscentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean): LongInt;
begin
  case Baseline of
    kAlphabeticBaseline: Result := FAscent;
    { the odd pixel goes above }
    kCentralBaseline: Result := Height - Height div 2;
    kTextUnderBaseline: Result := Height;
    kIdeographicUnderBaseline:
      if ApplyBaselineTable and IdeographicBaseline.HasValue then Result := FAscent - LRoundF(IdeographicBaseline.Value)
      else Result := Height;
    kXMiddleBaseline: Result := FAscent - Trunc(FXHeight / 2);
    kMathBaseline:
      { it is the hanging one there too }
      if ApplyBaselineTable and HangingBaseline.HasValue then Result := FAscent - LRoundF(HangingBaseline.Value)
      else Result := FAscent div 2;
    kHangingBaseline: Result := FAscent * 2 div 10;
    else Result := 0;
  end;
end;

{ so that both together are always the height }
function TFontMetrics.DescentTo(Baseline: TFontBaseline; ApplyBaselineTable: Boolean): LongInt;
begin
  if Baseline = kAlphabeticBaseline then Result := FDescent
  else Result := Height - AscentTo(Baseline, ApplyBaselineTable);
end;

function TFontMetrics.Height: LongInt;
begin
  Result := FAscent + FDescent;
end;

{ moves a height from one baseline to another }
function TFontMetrics.ConvertBaseline(Value: Single; To_, From: TFontBaseline): Single;
begin
  if From = To_ then Result := Value
  else Result := FloatAscentTo(To_) - FloatAscentTo(From) + Value;
end;

function TFontMetrics.Alphabetic(Baseline: TFontBaseline): Single;
begin
  Result := ConvertBaseline(0, Baseline);
end;

function TFontMetrics.CapHeightTo(Baseline: TFontBaseline): Single;
begin
  Result := ConvertBaseline(CapHeight, Baseline);
end;

function TFontMetrics.XHeightTo(Baseline: TFontBaseline): Single;
begin
  Result := ConvertBaseline(FXHeight, Baseline);
end;

function TFontMetrics.LineGap: LongInt;
begin
  Result := LRoundF(FLineGap);
end;

function TFontMetrics.LineSpacing: LongInt;
begin
  Result := LRoundF(FLineSpacing);
end;

procedure TFontMetrics.SetLineGap(Value: Single);
begin
  FLineGap := Value;
end;

procedure TFontMetrics.SetLineSpacing(Value: Single);
begin
  FLineSpacing := Value;
end;

{ a font can also claim that it is 0, which is of no use }
function TFontMetrics.HasXHeight: Boolean;
begin
  Result := FHasXHeight and (FXHeight > 0);
end;

procedure TFontMetrics.SetHasXHeight(Value: Boolean);
begin
  FHasXHeight := Value;
end;

function TFontMetrics.FixedAscent(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatRound(FloatAscentTo(Baseline));
end;

function TFontMetrics.FixedDescent(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatRound(FloatDescentTo(Baseline));
end;

function TFontMetrics.FixedAlphabetic(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatRound(Alphabetic(Baseline));
end;

function TFontMetrics.FixedCapHeight(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatRound(CapHeightTo(Baseline));
end;

function TFontMetrics.FixedXHeight(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatRound(XHeightTo(Baseline));
end;

function TFontMetrics.FixedLineSpacing: TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatRound(FLineSpacing);
end;

{ with fractions of a pixel, for lines that keep them }
function TFontMetrics.GetFloatFontHeight(Baseline: TFontBaseline): TFontHeight;
begin
  Result := TFontHeight.Create(FixedAscent(Baseline), FixedDescent(Baseline));
end;

{ in whole pixels, as most lines are }
function TFontMetrics.GetFontHeight(Baseline: TFontBaseline): TFontHeight;
begin
  Result := TFontHeight.Create(LayoutUnit(AscentTo(Baseline)), LayoutUnit(DescentTo(Baseline)));
end;

end.
