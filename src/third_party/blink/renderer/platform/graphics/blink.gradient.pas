{ blink.gradient - colours that go over into each other, as CSS and SVG have them. After
  Chromium 150's third_party/blink/renderer/platform/graphics/gradient.h and .cc.
  Copyright (C) 2006, 2007, 2008, 2009, 2010, 2011, 2012, 2013 Apple Inc. All rights
  reserved. Copyright (C) 2007 Alp Toker. Copyright (C) 2013 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. See licences/blink-apple.txt.

  What is different here: no dark mode, and no colour filters. }
unit blink.gradient;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$scopedenums on}

interface

uses blink.color, gfx.geometry, skia.matrix, skia.shader;

type
  { along a line, between two circles, or around a point }
  TGradientKind = (kLinear, kRadial, kConic);
  { what comes before the first colour and after the last: the same colour, back again,
    or from the beginning }
  TGradientSpreadMethod = (kPad, kReflect, kRepeat);

  { a colour and its place, where 0 is the beginning and 1 the end }
  TGradientColorStop = record
    Stop: Single;
    Color: TColor;
  end;

  TGradient = class
  private
    FKind: TGradientKind;
    FPoint0, FPoint1: TPointF;
    { of the two circles, or the first and the last angle in degrees }
    FRadius0, FRadius1: Single;
    FAspectRatio, FRotation: Single;
    FStops: array of TGradientColorStop;
    procedure SortStops;
  public
    SpreadMethod: TGradientSpreadMethod;
    PremultipliedAlpha: Boolean;
    { one without room is not drawn }
    DisallowsDegenerate: Boolean;
    { kNone: as the colours are }
    ColorSpace: TColorSpace;
    HueMethod: THueInterpolationMethod;
    constructor CreateLinear(const Point0, Point1: TPointF);
    { from one circle to another. AspectRatio: how much wider than high }
    constructor CreateRadial(const Center0: TPointF; Radius0: Single; const Center1: TPointF;
      Radius1: Single; AspectRatio: Single = 1);
    { angles in degrees, 0 is up }
    constructor CreateConic(const Center: TPointF; Rotation, StartAngle, EndAngle: Single);
    procedure AddColorStop(Stop: Double; const Color: TColor);
    { to be drawn with dithering }
    function CreateShader(const Local: TSkMatrix): ISkShader;
  end;

implementation

uses blink.optional, skia.color, skia.gradient, skia.rect;

type
  { the colours as Skia is to have them }
  TStopList = record
    Gradient: TSkGradient;
    procedure Add(Position: Single; const Color: TSkColor4f);
  end;

{ adds one colour at one place }
procedure TStopList.Add(Position: Single; const Color: TSkColor4f);
begin
  Gradient.Positions := Gradient.Positions + [Position];
  Gradient.Colors := Gradient.Colors + [Color];
end;

{ numbers that are too large for Skia are cut off }
function ToSkPoint(const P: TPointF): TSkPoint;
begin
  Result := TSkPoint.Make(ClampFloatGeometry(P.X), ClampFloatGeometry(P.Y));
end;

constructor TGradient.CreateLinear(const Point0, Point1: TPointF);
begin
  inherited Create;
  FKind := TGradientKind.kLinear;
  FPoint0 := Point0;
  FPoint1 := Point1;
  ColorSpace := TColorSpace.kNone;
end;

constructor TGradient.CreateRadial(const Center0: TPointF; Radius0: Single; const Center1: TPointF;
  Radius1: Single; AspectRatio: Single);
begin
  CreateLinear(Center0, Center1);
  FKind := TGradientKind.kRadial;
  FRadius0 := Radius0;
  FRadius1 := Radius1;
  FAspectRatio := AspectRatio;
end;

{ the angles are kept where the others have their radii }
constructor TGradient.CreateConic(const Center: TPointF; Rotation, StartAngle, EndAngle: Single);
begin
  CreateLinear(Center, Center);
  FKind := TGradientKind.kConic;
  FRotation := Rotation;
  FRadius0 := StartAngle;
  FRadius1 := EndAngle;
end;

procedure TGradient.AddColorStop(Stop: Double; const Color: TColor);
begin
  SetLength(FStops, Length(FStops) + 1);
  FStops[High(FStops)].Stop := ClampFloatGeometry(Stop);
  FStops[High(FStops)].Color := Color;
end;

{ those at the same place stay in their order }
procedure TGradient.SortStops;
var I, J: LongInt; S: TGradientColorStop;
begin
  for I := 1 to High(FStops) do
  begin
    S := FStops[I];
    J := I;
    while (J > 0) and (S.Stop < FStops[J - 1].Stop) do
    begin
      FStops[J] := FStops[J - 1];
      Dec(J);
    end;
    FStops[J] := S;
  end;
end;

{ what a colour does not have is taken from its neighbour }
function ResolveMissing(const Color, Neighbor: TColor; Space: TColorSpace): TSkColor4f;
var N: TColor;

  function Pick(IsNone: Boolean; Own, Other: Single): TColorParam;
  begin
    if IsNone then Result := Other else Result := Own;
  end;

begin
  N := Neighbor;
  N.ConvertToColorSpaceForInterpolation(Space);
  Result := TColor.FromColorSpace(Space, Pick(Color.Param0IsNone, Color.Param0, N.Param0),
    Pick(Color.Param1IsNone, Color.Param1, N.Param1), Pick(Color.Param2IsNone, Color.Param2, N.Param2),
    Pick(Color.AlphaIsNone, Color.Alpha, N.Alpha)).ToSkColor4f;
end;

{ gives Skia what it needs: the colours in its own form, and a matrix for what it cannot
  do itself }
function TGradient.CreateShader(const Local: TSkMatrix): ISkShader;
const
  { what each of our colour spaces is called there; those that it does not have become a
    near one }
  kSpaces: array[TColorSpace] of TSkInterpolationSpace = (kSkInterpolateSRGB,
    kSkInterpolateSRGBLinear, kSkInterpolateDisplayP3, kSkInterpolateSRGBLinear,
    kSkInterpolateA98RGB, kSkInterpolateProphotoRGB, kSkInterpolateRec2020,
    kSkInterpolateSRGBLinear, kSkInterpolateSRGBLinear, kSkInterpolateSRGBLinear,
    kSkInterpolateLab, kSkInterpolateOKLab, kSkInterpolateLCH, kSkInterpolateOKLCH,
    kSkInterpolateSRGB, kSkInterpolateHSL, kSkInterpolateHWB, kSkInterpolateSRGB);
  kTileModes: array[TGradientSpreadMethod] of TSkTileMode = (kSkTileClamp, kSkTileMirror, kSkTileRepeat);
  kHueMethods: array[THueInterpolationMethod] of TSkHueMethod = (kSkHueShorter, kSkHueLonger,
    kSkHueIncreasing, kSkHueDecreasing);
var
  Space, StopSpace: TColorSpace; List: TStopList; I, Last: LongInt; C: TColor;
  M: TSkMatrix; Radius0, Radius1: Single; IsDegenerate: Boolean;
begin
  { the colours may have been given in any order }
  SortStops;
  Last := High(FStops);
  Space := ColorSpace;
  if Space = TColorSpace.kNone then
  begin
    { all colours of the old kind, or as the first new one is }
    Space := TColorSpace.kSRGB;
    for I := 0 to Last do
    begin
      StopSpace := FStops[I].Color.GetColorInterpolationSpace;
      if StopSpace <> TColorSpace.kSRGBLegacy then
      begin
        Space := StopSpace;
        Break;
      end;
    end;
  end;

  { with nothing to show it is transparent }
  List := Default(TStopList);
  if FStops = nil then List.Add(0, TSkColor4f.Create(0, 0, 0, 0))
  { the first colour also fills what is before it. With the longer way around it would
    turn there, so not then }
  else if (FStops[0].Stop > 0) and (HueMethod <> THueInterpolationMethod.kLonger) then
    List.Add(0, FStops[0].Color.ToSkColor4f);
  for I := 0 to Last do
  begin
    C := FStops[I].Color;
    C.ConvertToColorSpaceForInterpolation(Space);
    { a colour that has all its parts goes in as it is }
    if not C.HasNoneParams then List.Add(FStops[I].Stop, C.ToSkColor4f)
    else if Last = 0 then
      { a single one has no neighbour, so what is missing counts as 0 }
      List.Add(FStops[I].Stop, ResolveMissing(C, TColor.FromColorSpace(C.ColorSpace, TColorParam.None,
        TColorParam.None, TColorParam.None), Space))
    else
    begin
      { one that lacks something goes in twice: as its left neighbour sees it, and as
        its right one does }
      if I <> 0 then List.Add(FStops[I].Stop, ResolveMissing(C, FStops[I - 1].Color, Space));
      if I <> Last then List.Add(FStops[I].Stop, ResolveMissing(C, FStops[I + 1].Color, Space));
    end;
  end;
  { and the last colour fills what is after it }
  I := High(List.Gradient.Colors);
  if (List.Gradient.Positions[I] < 1) and (HueMethod <> THueInterpolationMethod.kLonger) then
    List.Add(1, List.Gradient.Colors[I]);
  List.Gradient.TileMode := kTileModes[SpreadMethod];
  List.Gradient.Space := kSpaces[Space];
  List.Gradient.HueMethod := kHueMethods[HueMethod];
  List.Gradient.InPremul := PremultipliedAlpha;

  M := Local;
  Radius0 := FRadius0;
  Radius1 := FRadius1;
  { both points are the same, so there is no direction to go }
  IsDegenerate := (FPoint0.X = FPoint1.X) and (FPoint0.Y = FPoint1.Y);
  if FKind = TGradientKind.kRadial then
  begin
    if FAspectRatio <> 1 then
      { an ellipse is a circle that was pressed together }
      M := TSkMatrix.Concat(M, TSkMatrix.Scale(1, Single(1) / FAspectRatio, TSkPoint.Make(FPoint0.X, FPoint0.Y)));
    Radius0 := ClampFloatGeometry(Radius0);
    if Radius0 < 0 then Radius0 := 0;
    Radius1 := ClampFloatGeometry(Radius1);
    if Radius1 < 0 then Radius1 := 0;
  end;
  { also the radii are the same: nothing would be between them }
  if DisallowsDegenerate and IsDegenerate and (Radius0 = Radius1) then Exit(SkMakeEmptyShader);
  case FKind of
    TGradientKind.kLinear:
      Result := SkMakeLinearGradient(ToSkPoint(FPoint0), ToSkPoint(FPoint1), List.Gradient, @M);
    TGradientKind.kRadial:
      Result := SkMakeTwoPointConicalGradient(ToSkPoint(FPoint0), Radius0, ToSkPoint(FPoint1), Radius1,
        List.Gradient, @M);
    TGradientKind.kConic:
      begin
        { Skia begins at the right }
        if FRotation <> 90 then
          M := TSkMatrix.Concat(M, TSkMatrix.RotateDeg(FRotation - Single(90),
            TSkPoint.Make(FPoint0.X, FPoint0.Y)));
        Result := SkMakeSweepGradient(TSkPoint.Make(FPoint0.X, FPoint0.Y), Radius0, Radius1,
          List.Gradient, @M);
      end;
  end;
  { Skia would not make it, so it is only the last colour }
  if Result = nil then Result := SkMakeColorShader(List.Gradient.Colors[High(List.Gradient.Colors)]);
end;

end.
