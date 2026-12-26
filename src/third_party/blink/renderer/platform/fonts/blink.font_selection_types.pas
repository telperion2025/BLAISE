{ blink.font_selection_types - how bold, wide and slanted a font shall be, and
  which one of a family comes closest. After Chromium 150's
  third_party/blink/renderer/platform/fonts/font_selection_types.h,
  font_selection_types.cc, font_selection_algorithm.h and
  font_selection_algorithm.cc. Copyright 2017 Apple Inc., Copyright 2017-2023
  The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE. }
unit blink.font_selection_types;

{$mode delphi}{$H+}{$excessprecision off}

interface

type
  { in quarters }
  TFontSelectionValue = record
  private
    FRaw: SmallInt;
  public
    class function Create(Value: Single): TFontSelectionValue; static;
    class function FromRaw(Raw: LongInt): TFontSelectionValue; static; inline;
    function ToFloat: Single; inline;
    function ClampToObliqueRange: TFontSelectionValue;
    class operator Negative(const A: TFontSelectionValue): TFontSelectionValue; inline;
    class operator Add(const A, B: TFontSelectionValue): TFontSelectionValue; inline;
    class operator Subtract(const A, B: TFontSelectionValue): TFontSelectionValue; inline;
    class operator Equal(const A, B: TFontSelectionValue): Boolean; inline;
    class operator NotEqual(const A, B: TFontSelectionValue): Boolean; inline;
    class operator LessThan(const A, B: TFontSelectionValue): Boolean; inline;
    class operator LessThanOrEqual(const A, B: TFontSelectionValue): Boolean; inline;
    class operator GreaterThan(const A, B: TFontSelectionValue): Boolean; inline;
    class operator GreaterThanOrEqual(const A, B: TFontSelectionValue): Boolean; inline;
    property RawValue: SmallInt read FRaw;
  end;

const
  kNormalSlopeValue: TFontSelectionValue = (FRaw: 0);
  { this and more is italic }
  kItalicSlopeValue: TFontSelectionValue = (FRaw: 14 * 4);
  kMaxObliqueValue: TFontSelectionValue = (FRaw: 90 * 4);
  kMinObliqueValue: TFontSelectionValue = (FRaw: -90 * 4);

  { this and more is bold }
  kBoldThreshold: TFontSelectionValue = (FRaw: 600 * 4);
  kMinWeightValue: TFontSelectionValue = (FRaw: 1 * 4);
  kMaxWeightValue: TFontSelectionValue = (FRaw: 1000 * 4);
  kBoldWeightValue: TFontSelectionValue = (FRaw: 700 * 4);
  kNormalWeightValue: TFontSelectionValue = (FRaw: 400 * 4);

  kUltraCondensedWidthValue: TFontSelectionValue = (FRaw: 50 * 4);
  kExtraCondensedWidthValue: TFontSelectionValue = (FRaw: 250);
  kCondensedWidthValue: TFontSelectionValue = (FRaw: 75 * 4);
  kSemiCondensedWidthValue: TFontSelectionValue = (FRaw: 350);
  kNormalWidthValue: TFontSelectionValue = (FRaw: 100 * 4);
  kSemiExpandedWidthValue: TFontSelectionValue = (FRaw: 450);
  kExpandedWidthValue: TFontSelectionValue = (FRaw: 125 * 4);
  kExtraExpandedWidthValue: TFontSelectionValue = (FRaw: 150 * 4);
  kUltraExpandedWidthValue: TFontSelectionValue = (FRaw: 200 * 4);

type
  TFontSelectionRange = record
    Minimum, Maximum: TFontSelectionValue;
    { the page did not give it, so the font itself may say }
    IsSetFromAuto: Boolean;
    class function Create(const AMinimum, AMaximum: TFontSelectionValue;
      SetFromAuto: Boolean = True): TFontSelectionRange; overload; static;
    class function Create(const Value: TFontSelectionValue): TFontSelectionRange; overload; static;
    function IsValid: Boolean; inline;
    function IsRange: Boolean; inline;
    procedure Expand(const Other: TFontSelectionRange);
    function Includes(const Target: TFontSelectionValue): Boolean; inline;
    function ClampToRange(const Value: TFontSelectionValue): TFontSelectionValue;
    class operator Equal(const A, B: TFontSelectionRange): Boolean;
  end;

  TFontSelectionRequest = record
    Weight, Width, Slope: TFontSelectionValue;
    class function Create(const AWeight, AWidth, ASlope: TFontSelectionValue): TFontSelectionRequest; static;
    class operator Equal(const A, B: TFontSelectionRequest): Boolean;
  end;

  { what a font can be }
  TFontSelectionCapabilities = record
    Width, Slope, Weight: TFontSelectionRange;
    class function Create(const AWidth, ASlope, AWeight: TFontSelectionRange): TFontSelectionCapabilities; static;
    procedure Expand(const Other: TFontSelectionCapabilities);
    function IsValid: Boolean;
    function HasRange: Boolean;
    class operator Equal(const A, B: TFontSelectionCapabilities): Boolean;
  end;

  TFontSelectionAlgorithm = record
  private
    FRequest: TFontSelectionRequest;
    FBounds: TFontSelectionCapabilities;
  public
    { Bounds is what all fonts to choose from can be together }
    class function Create(const Request: TFontSelectionRequest;
      const Bounds: TFontSelectionCapabilities): TFontSelectionAlgorithm; static;
    function StretchDistance(const Capabilities: TFontSelectionCapabilities): TFontSelectionValue;
    function StyleDistance(const Capabilities: TFontSelectionCapabilities): TFontSelectionValue;
    function WeightDistance(const Capabilities: TFontSelectionCapabilities): TFontSelectionValue;
    function IsBetterMatchForRequest(const First, Second: TFontSelectionCapabilities): Boolean;
  end;

implementation

const
  kUpperWeightSearchThreshold: TFontSelectionValue = (FRaw: 500 * 4);
  kLowerWeightSearchThreshold: TFontSelectionValue = (FRaw: 400 * 4);
  kZero: TFontSelectionValue = (FRaw: 0);

function MinOf(const A, B: TFontSelectionValue): TFontSelectionValue; inline;
begin
  if B < A then Result := B else Result := A;
end;

function MaxOf(const A, B: TFontSelectionValue): TFontSelectionValue; inline;
begin
  if B > A then Result := B else Result := A;
end;

{ TFontSelectionValue }

class function TFontSelectionValue.Create(Value: Single): TFontSelectionValue;
begin
  Value := Value * 4;
  if Value > High(SmallInt) then Result.FRaw := High(SmallInt)
  else if Value < Low(SmallInt) then Result.FRaw := Low(SmallInt)
  else Result.FRaw := Trunc(Value);
end;

class function TFontSelectionValue.FromRaw(Raw: LongInt): TFontSelectionValue;
begin
  Result.FRaw := Raw;
end;

function TFontSelectionValue.ToFloat: Single;
begin
  Result := FRaw / 4;
end;

function TFontSelectionValue.ClampToObliqueRange: TFontSelectionValue;
begin
  Result := MinOf(MaxOf(Self, kMinObliqueValue), kMaxObliqueValue);
end;

class operator TFontSelectionValue.Negative(const A: TFontSelectionValue): TFontSelectionValue;
begin
  Result.FRaw := -A.FRaw;
end;

class operator TFontSelectionValue.Add(const A, B: TFontSelectionValue): TFontSelectionValue;
begin
  Result.FRaw := A.FRaw + B.FRaw;
end;

class operator TFontSelectionValue.Subtract(const A, B: TFontSelectionValue): TFontSelectionValue;
begin
  Result.FRaw := A.FRaw - B.FRaw;
end;

class operator TFontSelectionValue.Equal(const A, B: TFontSelectionValue): Boolean;
begin
  Result := A.FRaw = B.FRaw;
end;

class operator TFontSelectionValue.NotEqual(const A, B: TFontSelectionValue): Boolean;
begin
  Result := A.FRaw <> B.FRaw;
end;

class operator TFontSelectionValue.LessThan(const A, B: TFontSelectionValue): Boolean;
begin
  Result := A.FRaw < B.FRaw;
end;

class operator TFontSelectionValue.LessThanOrEqual(const A, B: TFontSelectionValue): Boolean;
begin
  Result := A.FRaw <= B.FRaw;
end;

class operator TFontSelectionValue.GreaterThan(const A, B: TFontSelectionValue): Boolean;
begin
  Result := A.FRaw > B.FRaw;
end;

class operator TFontSelectionValue.GreaterThanOrEqual(const A, B: TFontSelectionValue): Boolean;
begin
  Result := A.FRaw >= B.FRaw;
end;

{ TFontSelectionRange }

class function TFontSelectionRange.Create(const AMinimum, AMaximum: TFontSelectionValue;
  SetFromAuto: Boolean): TFontSelectionRange;
begin
  Result.Minimum := AMinimum;
  Result.Maximum := AMaximum;
  Result.IsSetFromAuto := SetFromAuto;
end;

class function TFontSelectionRange.Create(const Value: TFontSelectionValue): TFontSelectionRange;
begin
  Result := TFontSelectionRange.Create(Value, Value);
end;

function TFontSelectionRange.IsValid: Boolean;
begin
  Result := Minimum <= Maximum;
end;

function TFontSelectionRange.IsRange: Boolean;
begin
  Result := Maximum > Minimum;
end;

procedure TFontSelectionRange.Expand(const Other: TFontSelectionRange);
begin
  Assert(Other.IsValid);
  if not IsValid then
  begin
    Self := Other;
    Exit;
  end;
  Minimum := MinOf(Minimum, Other.Minimum);
  Maximum := MaxOf(Maximum, Other.Maximum);
end;

function TFontSelectionRange.Includes(const Target: TFontSelectionValue): Boolean;
begin
  Result := (Target >= Minimum) and (Target <= Maximum);
end;

function TFontSelectionRange.ClampToRange(const Value: TFontSelectionValue): TFontSelectionValue;
begin
  Result := MinOf(MaxOf(Value, Minimum), Maximum);
end;

class operator TFontSelectionRange.Equal(const A, B: TFontSelectionRange): Boolean;
begin
  Result := (A.Minimum = B.Minimum) and (A.Maximum = B.Maximum);
end;

{ TFontSelectionRequest }

class function TFontSelectionRequest.Create(const AWeight, AWidth, ASlope: TFontSelectionValue): TFontSelectionRequest;
begin
  Result.Weight := AWeight;
  Result.Width := AWidth;
  Result.Slope := ASlope;
end;

class operator TFontSelectionRequest.Equal(const A, B: TFontSelectionRequest): Boolean;
begin
  Result := (A.Weight = B.Weight) and (A.Width = B.Width) and (A.Slope = B.Slope);
end;

{ TFontSelectionCapabilities }

class function TFontSelectionCapabilities.Create(
  const AWidth, ASlope, AWeight: TFontSelectionRange): TFontSelectionCapabilities;
begin
  Result.Width := AWidth;
  Result.Slope := ASlope;
  Result.Weight := AWeight;
end;

procedure TFontSelectionCapabilities.Expand(const Other: TFontSelectionCapabilities);
begin
  Width.Expand(Other.Width);
  Slope.Expand(Other.Slope);
  Weight.Expand(Other.Weight);
end;

function TFontSelectionCapabilities.IsValid: Boolean;
begin
  Result := Width.IsValid and Slope.IsValid and Weight.IsValid;
end;

function TFontSelectionCapabilities.HasRange: Boolean;
begin
  Result := Width.IsRange or Slope.IsRange or Weight.IsRange;
end;

class operator TFontSelectionCapabilities.Equal(const A, B: TFontSelectionCapabilities): Boolean;
begin
  Result := (A.Width = B.Width) and (A.Slope = B.Slope) and (A.Weight = B.Weight);
end;

{ TFontSelectionAlgorithm }

class function TFontSelectionAlgorithm.Create(const Request: TFontSelectionRequest;
  const Bounds: TFontSelectionCapabilities): TFontSelectionAlgorithm;
begin
  Result.FRequest := Request;
  Result.FBounds := Bounds;
end;

function TFontSelectionAlgorithm.StretchDistance(const Capabilities: TFontSelectionCapabilities): TFontSelectionValue;
begin
  with Capabilities do
  begin
    if Width.Includes(FRequest.Width) then Exit(kZero);
    if FRequest.Width > kNormalWidthValue then
    begin
      if Width.Minimum > FRequest.Width then Exit(Width.Minimum - FRequest.Width);
      Exit(MaxOf(FRequest.Width, FBounds.Width.Maximum) - Width.Maximum);
    end;
    if Width.Maximum < FRequest.Width then Exit(FRequest.Width - Width.Maximum);
    Result := Width.Minimum - MinOf(FRequest.Width, FBounds.Width.Minimum);
  end;
end;

function TFontSelectionAlgorithm.StyleDistance(const Capabilities: TFontSelectionCapabilities): TFontSelectionValue;
begin
  with Capabilities do
  begin
    if Slope.Includes(FRequest.Slope) then Exit(kZero);
    if FRequest.Slope >= kItalicSlopeValue then
    begin
      if Slope.Minimum > FRequest.Slope then Exit(Slope.Minimum - FRequest.Slope);
      Exit(MaxOf(FRequest.Slope, FBounds.Slope.Maximum) - Slope.Maximum);
    end;
    if FRequest.Slope >= kZero then
    begin
      if (Slope.Maximum >= kZero) and (Slope.Maximum < FRequest.Slope) then Exit(FRequest.Slope - Slope.Maximum);
      if Slope.Minimum > FRequest.Slope then Exit(Slope.Minimum);
      Exit(MaxOf(FRequest.Slope, FBounds.Slope.Maximum) - Slope.Maximum);
    end;
    if FRequest.Slope > -kItalicSlopeValue then
    begin
      if (Slope.Minimum > FRequest.Slope) and (Slope.Minimum <= kZero) then Exit(Slope.Minimum - FRequest.Slope);
      if Slope.Maximum < FRequest.Slope then Exit(-Slope.Maximum);
      Exit(Slope.Minimum - MinOf(FRequest.Slope, FBounds.Slope.Minimum));
    end;
    if Slope.Maximum < FRequest.Slope then Exit(FRequest.Slope - Slope.Maximum);
    Result := Slope.Minimum - MinOf(FRequest.Slope, FBounds.Slope.Minimum);
  end;
end;

function TFontSelectionAlgorithm.WeightDistance(const Capabilities: TFontSelectionCapabilities): TFontSelectionValue;
begin
  with Capabilities do
  begin
    if Weight.Includes(FRequest.Weight) then Exit(kZero);
    if (FRequest.Weight >= kLowerWeightSearchThreshold) and (FRequest.Weight <= kUpperWeightSearchThreshold) then
    begin
      if (Weight.Minimum > FRequest.Weight) and (Weight.Minimum <= kUpperWeightSearchThreshold) then
        Exit(Weight.Minimum - FRequest.Weight);
      if Weight.Maximum < FRequest.Weight then Exit(kUpperWeightSearchThreshold - Weight.Maximum);
      Exit(Weight.Minimum - MinOf(FRequest.Weight, FBounds.Weight.Minimum));
    end;
    if FRequest.Weight < kLowerWeightSearchThreshold then
    begin
      if Weight.Maximum < FRequest.Weight then Exit(FRequest.Weight - Weight.Maximum);
      Exit(Weight.Minimum - MinOf(FRequest.Weight, FBounds.Weight.Minimum));
    end;
    if Weight.Minimum > FRequest.Weight then Exit(Weight.Minimum - FRequest.Weight);
    Result := MaxOf(FRequest.Weight, FBounds.Weight.Maximum) - Weight.Maximum;
  end;
end;

function TFontSelectionAlgorithm.IsBetterMatchForRequest(const First, Second: TFontSelectionCapabilities): Boolean;
var A, B: TFontSelectionValue;
begin
  A := StretchDistance(First);
  B := StretchDistance(Second);
  if A <> B then Exit(A < B);
  A := StyleDistance(First);
  B := StyleDistance(Second);
  if A <> B then Exit(A < B);
  Result := WeightDistance(First) < WeightDistance(Second);
end;

end.
