{ blink.style_alignment - align-self, justify-content and their relatives, as layout asks for them. After Chromium
  150's third_party/blink/renderer/core/style/style_self_alignment_data.h, style_content_alignment_data.h, and the
  parts of computed_style.cc and css/resolver/style_builder_converter.cc about them. Copyright 2015 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The style keeps the CSS values. They are read here.
  - No anchors, so anchor-center is always center. }
unit blink.style_alignment;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses blink.css_value, blink.computed_style;

type
  TItemPosition = (kLegacy, kAuto, kNormal, kStretch, kBaseline, kLastBaseline, kCenter, kStart, kEnd, kSelfStart,
    kSelfEnd, kFlexStart, kFlexEnd, kLeft, kRight);
  TContentPosition = (kNormal, kBaseline, kLastBaseline, kCenter, kStart, kEnd, kFlexStart, kFlexEnd, kLeft, kRight);
  TContentDistribution = (kDefault, kSpaceBetween, kSpaceAround, kSpaceEvenly, kStretch);
  TOverflowAlignment = (kDefault, kUnsafe, kSafe);

  TSelfAlignment = record
    Position: TItemPosition;
    Overflow: TOverflowAlignment;
    { justify-items: legacy right. Position is the second word }
    IsLegacy: Boolean;
    class function Create(APosition: TItemPosition): TSelfAlignment; static;
  end;

  TContentAlignment = record
    Position: TContentPosition;
    Distribution: TContentDistribution;
    Overflow: TOverflowAlignment;
    function IsNormal: Boolean;
  end;

function ToSelfAlignment(Value: TCSSValue): TSelfAlignment;
function ToContentAlignment(Value: TCSSValue): TContentAlignment;

{ of a box in ParentStyle's box. auto is what that says for all, and normal is Normal. ParentStyle may be nil: then
  auto is Normal too }
function ResolvedAlignSelf(Style: TComputedStyle; Normal: TItemPosition; ParentStyle: TComputedStyle): TSelfAlignment;
function ResolvedJustifySelf(Style: TComputedStyle; Normal: TItemPosition; ParentStyle: TComputedStyle):
  TSelfAlignment;

implementation

uses blink.css_value_keywords, blink.css_values;

class function TSelfAlignment.Create(APosition: TItemPosition): TSelfAlignment;
begin
  Result.Position := APosition;
  Result.Overflow := TOverflowAlignment.kDefault;
  Result.IsLegacy := False;
end;

{ Nothing was set. }
function TContentAlignment.IsNormal: Boolean;
begin
  Result := (Position = TContentPosition.kNormal) and (Distribution = TContentDistribution.kDefault);
end;

function ToItemPosition(ID: TCSSValueID): TItemPosition;
begin
  case ID of
    TCSSValueID.kLegacy: Result := TItemPosition.kLegacy;
    TCSSValueID.kNormal: Result := TItemPosition.kNormal;
    TCSSValueID.kStretch: Result := TItemPosition.kStretch;
    TCSSValueID.kBaseline: Result := TItemPosition.kBaseline;
    TCSSValueID.kCenter, TCSSValueID.kAnchorCenter: Result := TItemPosition.kCenter;
    TCSSValueID.kStart: Result := TItemPosition.kStart;
    TCSSValueID.kEnd: Result := TItemPosition.kEnd;
    TCSSValueID.kSelfStart: Result := TItemPosition.kSelfStart;
    TCSSValueID.kSelfEnd: Result := TItemPosition.kSelfEnd;
    TCSSValueID.kFlexStart: Result := TItemPosition.kFlexStart;
    TCSSValueID.kFlexEnd: Result := TItemPosition.kFlexEnd;
    TCSSValueID.kLeft: Result := TItemPosition.kLeft;
    TCSSValueID.kRight: Result := TItemPosition.kRight;
  else
    Result := TItemPosition.kAuto;
  end;
end;

function ToOverflowAlignment(ID: TCSSValueID): TOverflowAlignment;
begin
  case ID of
    TCSSValueID.kUnsafe: Result := TOverflowAlignment.kUnsafe;
    TCSSValueID.kSafe: Result := TOverflowAlignment.kSafe;
  else
    Result := TOverflowAlignment.kDefault;
  end;
end;

function WordOf(Value: TCSSValue): TCSSValueID;
begin
  if Value is TCSSIdentifierValue then
    Result := TCSSIdentifierValue(Value).ValueID
  else
    Result := TCSSValueID.kInvalid;
end;

{ Such as "center", "safe center", "last baseline" or "legacy left". }
function ToSelfAlignment(Value: TCSSValue): TSelfAlignment;
var
  First: TCSSValueID;
begin
  if not (Value is TCSSValuePair) then
    Exit(TSelfAlignment.Create(ToItemPosition(WordOf(Value))));
  First := WordOf(TCSSValuePair(Value).First);
  Result := TSelfAlignment.Create(ToItemPosition(WordOf(TCSSValuePair(Value).Second)));
  case First of
    TCSSValueID.kLegacy: Result.IsLegacy := True;
    TCSSValueID.kFirst: Result.Position := TItemPosition.kBaseline;
    TCSSValueID.kLast: Result.Position := TItemPosition.kLastBaseline;
  else
    Result.Overflow := ToOverflowAlignment(First);
  end;
end;

{ Such as "space-between" or "first baseline". }
function ToContentAlignment(Value: TCSSValue): TContentAlignment;
var
  Data: TCSSContentDistributionValue;
begin
  Result := Default(TContentAlignment);
  if not (Value is TCSSContentDistributionValue) then
    Exit;
  Data := TCSSContentDistributionValue(Value);
  case Data.Distribution of
    TCSSValueID.kSpaceBetween: Result.Distribution := TContentDistribution.kSpaceBetween;
    TCSSValueID.kSpaceAround: Result.Distribution := TContentDistribution.kSpaceAround;
    TCSSValueID.kSpaceEvenly: Result.Distribution := TContentDistribution.kSpaceEvenly;
    TCSSValueID.kStretch: Result.Distribution := TContentDistribution.kStretch;
  end;
  case Data.Position of
    TCSSValueID.kBaseline, TCSSValueID.kFirstBaseline: Result.Position := TContentPosition.kBaseline;
    TCSSValueID.kLastBaseline: Result.Position := TContentPosition.kLastBaseline;
    TCSSValueID.kCenter: Result.Position := TContentPosition.kCenter;
    TCSSValueID.kStart: Result.Position := TContentPosition.kStart;
    TCSSValueID.kEnd: Result.Position := TContentPosition.kEnd;
    TCSSValueID.kFlexStart: Result.Position := TContentPosition.kFlexStart;
    TCSSValueID.kFlexEnd: Result.Position := TContentPosition.kFlexEnd;
    TCSSValueID.kLeft: Result.Position := TContentPosition.kLeft;
    TCSSValueID.kRight: Result.Position := TContentPosition.kRight;
  end;
  Result.Overflow := ToOverflowAlignment(Data.Overflow);
end;

{ "normal" means something else in each kind of layout, so the caller says what. }
function Resolved(const Value: TSelfAlignment; Normal: TItemPosition): TSelfAlignment;
begin
  if Value.Position in [TItemPosition.kLegacy, TItemPosition.kNormal, TItemPosition.kAuto] then
    Result := TSelfAlignment.Create(Normal)
  else
    Result := Value;
end;

{ align-self, or if that is auto, align-items of the parent. }
function ResolvedAlignSelf(Style: TComputedStyle; Normal: TItemPosition; ParentStyle: TComputedStyle): TSelfAlignment;
begin
  Result := ToSelfAlignment(Style.AlignSelf);
  if (ParentStyle <> nil) and (Result.Position = TItemPosition.kAuto) then
    Result := ToSelfAlignment(ParentStyle.AlignItems);
  Result := Resolved(Result, Normal);
end;

{ The same in the other direction. }
function ResolvedJustifySelf(Style: TComputedStyle; Normal: TItemPosition; ParentStyle: TComputedStyle):
  TSelfAlignment;
begin
  Result := ToSelfAlignment(Style.JustifySelf);
  if (ParentStyle <> nil) and (Result.Position = TItemPosition.kAuto) then
    Result := ToSelfAlignment(ParentStyle.JustifyItems);
  Result := Resolved(Result, Normal);
end;

end.
