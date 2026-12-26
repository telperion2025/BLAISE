{ blink.length_functions - how much a length is, once it is known of what a
  percentage is a part. After Chromium 150's third_party/blink/renderer/
  platform/geometry/length_functions.h and length_functions.cc. Copyright 1999
  Lars Knoll, 1999 Antti Koivisto, Copyright 2006-2011 Apple Inc., Copyright
  2011 Rik Cabanier, Copyright 2012 Adobe Systems Incorporated. Pascal version
  copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.length_functions;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses blink.length, blink.layout_unit;

{ auto and stretch are all of MaximumValue. min-content and the like must not come here }
function FloatValueForLength(const Length: TLength; MaximumValue: Single): Single; overload;
function FloatValueForLength(const Length: TLength; MaximumValue: Single; const Input: TEvaluationInput): Single;
  overload;
function ValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit): TLayoutUnit; overload;
function ValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit;
  const Input: TEvaluationInput): TLayoutUnit; overload;
{ here auto and stretch are 0 }
function MinimumValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit): TLayoutUnit; overload;
function MinimumValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit;
  const Input: TEvaluationInput): TLayoutUnit; overload;

implementation

uses Math;

{ of a type that has no value }
procedure Unreachable;
begin
  RunError(210);
end;

function FloatValueForLength(const Length: TLength; MaximumValue: Single): Single;
begin
  if Length.IsFixed then Result := Length.Pixels
  else Result := FloatValueForLength(Length, MaximumValue, Default(TEvaluationInput));
end;

function FloatValueForLength(const Length: TLength; MaximumValue: Single; const Input: TEvaluationInput): Single;
begin
  Result := 0;
  case Length.LengthType of
    TLengthType.kFixed: Result := Length.Pixels;
    TLengthType.kPercent: Result := EnsureRange(MaximumValue * Length.Percent / Single(100), -MaxSingle, MaxSingle);
    TLengthType.kStretch, TLengthType.kAuto: Result := MaximumValue;
    TLengthType.kCalculated: Result := Length.GetCalculationValue.NonNanEvaluate(MaximumValue, Input);
    else Unreachable;
  end;
end;

function MinimumValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit): TLayoutUnit;
begin
  if Length.IsFixed then Result := LayoutUnit(Length.Pixels)
  else Result := MinimumValueForLength(Length, MaximumValue, Default(TEvaluationInput));
end;

function MinimumValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit;
  const Input: TEvaluationInput): TLayoutUnit;
begin
  Result := LayoutUnit(0);
  case Length.LengthType of
    TLengthType.kFixed: Result := LayoutUnit(Length.Pixels);
    TLengthType.kPercent: Result := LayoutUnit(Single(MaximumValue.ToFloat * Length.Percent / Single(100)));
    TLengthType.kStretch, TLengthType.kAuto: ;
    TLengthType.kCalculated:
      Result := LayoutUnit(Length.GetCalculationValue.NonNanEvaluate(MaximumValue.ToFloat, Input));
    else Unreachable;
  end;
end;

function ValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit): TLayoutUnit;
begin
  if Length.IsFixed then Result := LayoutUnit(Length.Pixels)
  else Result := ValueForLength(Length, MaximumValue, Default(TEvaluationInput));
end;

function ValueForLength(const Length: TLength; const MaximumValue: TLayoutUnit;
  const Input: TEvaluationInput): TLayoutUnit;
begin
  if Length.LengthType in [TLengthType.kStretch, TLengthType.kAuto] then Result := MaximumValue
  else Result := MinimumValueForLength(Length, MaximumValue, Input);
end;

end.
