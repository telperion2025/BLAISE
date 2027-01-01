{ blink.box_border_painter - borders of boxes, and their corners. After Chromium 150's
  third_party/blink/renderer/core/paint/box_border_painter.h, box_border_painter.cc and contoured_border_geometry.cc,
  third_party/blink/renderer/core/style/border_edge.h and border_edge.cc, and
  third_party/blink/renderer/platform/graphics/styled_stroke_data.cc. Copyright 2009 Apple Inc. and 2013-2025 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Corners are round, as corner-shape and border-shape are not here yet, and with that a box inside of a border needs
    not know the outer one that it was made from.
  - No dark mode. }
unit blink.box_border_painter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.color, blink.computed_style, blink.css_value_keywords, blink.float_rounded_rect,
  blink.layout_geometry, cc.paint_op_buffer;

type
  { in the order in which CSS names them }
  TBoxSide = (kTopSide, kRightSide, kBottomSide, kLeftSide);
  TBoxSides = set of TBoxSide;

  { in this order the stronger one wins where cells of a table meet }
  TBorderStyle = (kNoBorder, kHiddenBorder, kInsetBorder, kGrooveBorder, kOutsetBorder, kRidgeBorder, kDottedBorder,
    kDashedBorder, kSolidBorder, kDoubleBorder);

  { what has to be done so that the background does not show at the outer side of a round border }
  TBleedAvoidance = (kBleedNone, kBleedShrinkBackground, kBleedClipOnly, kBleedClipLayer);

  { one side of the border }
  TBorderEdge = record
    Width: LongInt;
    Color: TColor;
    Style: TBorderStyle;
    IsPresent: Boolean;
    class function Create(AWidth: LongInt; const AColor: TColor; AStyle: TBorderStyle;
      Present: Boolean = True): TBorderEdge; static;
    function HasVisibleColorAndStyle: Boolean;
    function ShouldRender: Boolean;
    { it takes space, but nothing is to be seen there }
    function PresentButInvisible: Boolean;
    function ObscuresBackgroundEdge: Boolean;
    function ObscuresBackground: Boolean;
    function UsedWidth: LongInt;
    { of a double line: where the outer third ends, and where the inner one starts }
    function OuterStripeWidth: LongInt;
    function InnerStripeWidth: LongInt;
    procedure ClampWidth(Maximum: LongInt);
  end;
  TBorderEdges = array[TBoxSide] of TBorderEdge;

  { the pen for dashes and dots }
  TStrokeStyle = (kSolidStroke, kDottedStroke, kDashedStroke, kDoubleStroke, kWavyStroke);

const
  kAllSides = [kTopSide, kRightSide, kBottomSide, kLeftSide];

{ is the box cut out by a clip already? }
function BleedAvoidanceIsClipping(Bleed: TBleedAvoidance): Boolean; inline;
function BorderStyleOf(Word: TCSSValueID): TBorderStyle;
{ thin double lines and ridges are drawn as solid ones }
function EffectiveBorderStyle(Style: TBorderStyle; Width: LongInt): TBorderStyle;
{ widths, colors and styles as the style has them }
function BorderEdgesOf(Style: TComputedStyle; Sides: TBoxSides = kAllSides): TBorderEdges;
function HasBorderRadius(Style: TComputedStyle): Boolean;

{ the outer side of the border, on whole pixels }
function SnappedRoundedBorder(Style: TComputedStyle; const BorderRect: TPhysicalRect;
  Sides: TBoxSides = kAllSides): TFloatRoundedRect;
{ the same where it is, between pixels }
function RoundedBorder(Style: TComputedStyle; const BorderRect: TPhysicalRect): TFloatRoundedRect;
{ and the inner side }
function SnappedRoundedInnerBorder(Style: TComputedStyle; const BorderRect: TPhysicalRect;
  Sides: TBoxSides = kAllSides): TFloatRoundedRect;
{ or further out, or further in }
function SnappedRoundedBorderWithOutsets(Style: TComputedStyle; const BorderRect: TPhysicalRect;
  const Outsets: TPhysicalBoxStrut; Sides: TBoxSides = kAllSides): TFloatRoundedRect;

procedure PaintBoxBorder(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Bleed: TBleedAvoidance = kBleedNone; Sides: TBoxSides = kAllSides);
{ only its place, in black: a mask for background-clip: border-area }
procedure PaintBorderArea(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Bleed: TBleedAvoidance; Sides: TBoxSides);
{ an outline that is Width wide, InnerOutsets away from the box }
procedure PaintBoxOutline(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Width: LongInt; const InnerOutsets: TPhysicalBoxStrut);
{ one straight side by itself, as between cells of a table }
procedure DrawBoxSide(Context: TPaintRecorder; const EdgeRect: TRect; Side: TBoxSide; const Color: TColor;
  Style: TBorderStyle);
{ from A to B, which are above each other or side by side }
procedure DrawLineWithStyle(Context: TPaintRecorder; const A, B: TPoint; const Color: TColor; Thickness: Single;
  Stroke: TStrokeStyle);
{ gives Flags a pen for a line of so many pixels }
procedure SetupStroke(var Flags: TPaintFlags; Thickness: Single; Stroke: TStrokeStyle; PathLength: LongInt;
  DashThickness: LongInt = 0; IsClosed: Boolean = False);

implementation

uses
  Math, libm.singles, blink.css_value, blink.graphics_context, blink.layout_unit,
  blink.layout_style, blink.length, blink.length_functions, blink.style_color, skia.dash, skia.geometry,
  skia.paint, skia.path, skia.path_measure, skia.rect, skia.rrect, skia.scan_hair;

type
  Kw = TCSSValueID;

function BleedAvoidanceIsClipping(Bleed: TBleedAvoidance): Boolean;
begin
  Result := Bleed in [kBleedClipOnly, kBleedClipLayer];
end;

function BorderStyleOf(Word: TCSSValueID): TBorderStyle;
begin
  { the words of border-style }
  case Word of
    Kw.kHidden: Result := kHiddenBorder;
    Kw.kInset: Result := kInsetBorder;
    Kw.kGroove: Result := kGrooveBorder;
    Kw.kOutset: Result := kOutsetBorder;
    Kw.kRidge: Result := kRidgeBorder;
    Kw.kDotted: Result := kDottedBorder;
    Kw.kDashed: Result := kDashedBorder;
    Kw.kSolid: Result := kSolidBorder;
    Kw.kDouble: Result := kDoubleBorder;
  else
    Result := kNoBorder;
  end;
end;

{ of what is not less than 0 }
function RoundHalfUp(Value: Single): LongInt; inline;
begin
  Result := Trunc(Double(Value) + 0.5);
end;

{ ---- edges ------------------------------------------------------------------------- }

function EffectiveBorderStyle(Style: TBorderStyle; Width: LongInt): TBorderStyle;
begin
  { three lines need three pixels, and two need two }
  if ((Style = kDoubleBorder) and (Width < 3)) or ((Style in [kRidgeBorder, kGrooveBorder]) and (Width <= 1)) then
    Result := kSolidBorder
  else
    Result := Style;
end;

class function TBorderEdge.Create(AWidth: LongInt; const AColor: TColor; AStyle: TBorderStyle;
  Present: Boolean): TBorderEdge;
begin
  Result.Width := AWidth;
  Result.Color := AColor;
  Result.Style := EffectiveBorderStyle(AStyle, AWidth);
  Result.IsPresent := Present;
end;

function TBorderEdge.HasVisibleColorAndStyle: Boolean;
begin
  { can anything of it be seen? }
  Result := (Style > kHiddenBorder) and not Color.IsFullyTransparent;
end;

function TBorderEdge.ShouldRender: Boolean;
begin
  Result := IsPresent and (Width <> 0) and HasVisibleColorAndStyle;
end;

function TBorderEdge.PresentButInvisible: Boolean;
begin
  Result := (UsedWidth <> 0) and not HasVisibleColorAndStyle;
end;

function TBorderEdge.ObscuresBackgroundEdge: Boolean;
begin
  { what is behind it cannot be seen at its outer side }
  Result := IsPresent and Color.IsOpaque and not (Style in [kHiddenBorder, kDottedBorder, kDashedBorder]);
end;

function TBorderEdge.ObscuresBackground: Boolean;
begin
  { a double line has a gap in it }
  Result := ObscuresBackgroundEdge and (Style <> kDoubleBorder);
end;

function TBorderEdge.UsedWidth: LongInt;
begin
  if IsPresent then
    { 0 for a side that is on another line }
    Result := Width
  else
    Result := 0;
end;

function TBorderEdge.OuterStripeWidth: LongInt;
begin
  Result := RoundHalfUp(UsedWidth / Single(3));
end;

function TBorderEdge.InnerStripeWidth: LongInt;
begin
  Result := RoundHalfUp((UsedWidth * Single(2)) / Single(3));
end;

procedure TBorderEdge.ClampWidth(Maximum: LongInt);
begin
  if Width > Maximum then
  begin
    { a thinner one may need another style }
    Width := Maximum;
    Style := EffectiveBorderStyle(Style, Width);
  end;
end;

function BorderEdgesOf(Style: TComputedStyle; Sides: TBoxSides): TBorderEdges;
var
  Widths: TPhysicalBoxStrut;
  Current: TColor;

  function Edge(Side: TBoxSide; Width: TLayoutUnit; Color: TCSSValue; Line: TCSSValueID): TBorderEdge;
  begin
    { currentcolor is a light grey for the ones that have a light and a dark side }
    if (Line = Kw.kInset) or (Line = Kw.kOutset) or (Line = Kw.kRidge) or (Line = Kw.kGroove) then
      Result := TBorderEdge.Create(Width.ToInt, ResolveColor(Color, TColor.FromRGB(238, 238, 238)),
        BorderStyleOf(Line), Side in Sides)
    else
      Result := TBorderEdge.Create(Width.ToInt, ResolveColor(Color, Current), BorderStyleOf(Line), Side in Sides);
  end;

begin
  { how wide each side is, without those that have no line }
  Widths := Style.UsedBorderWidths;
  { for currentcolor }
  Current := ResolveColor(Style.Color, TColor.FromRGB(0, 0, 0));
  Result[kTopSide] := Edge(kTopSide, Widths.Top, Style.BorderTopColor, Style.BorderTopStyle);
  Result[kRightSide] := Edge(kRightSide, Widths.Right, Style.BorderRightColor, Style.BorderRightStyle);
  Result[kBottomSide] := Edge(kBottomSide, Widths.Bottom, Style.BorderBottomColor, Style.BorderBottomStyle);
  Result[kLeftSide] := Edge(kLeftSide, Widths.Left, Style.BorderLeftColor, Style.BorderLeftStyle);
end;

{ ---- where the border is ------------------------------------------------------------ }

{ one value for both, or one across and one down }
function RadiusOf(Value: TCSSValue; Zoom: Single; const Size: TSizeF): TSizeF;
var
  X, Y: TCSSValue;
begin
  Result := TSizeF.Create(0, 0);
  if Value = nil then
    Exit;
  X := Value;
  Y := Value;
  if Value is TCSSValuePair then
  begin
    X := TCSSValuePair(Value).First;
    Y := TCSSValuePair(Value).Second;
  end;
  { a percentage is of the side of the box }
  Result.Width := FloatValueForLength(ComputedLength(X, Zoom), Size.Width);
  Result.Height := FloatValueForLength(ComputedLength(Y, Zoom), Size.Height);
end;

function HasRadius(Value: TCSSValue): Boolean;

  function IsZero(V: TCSSValue): Boolean;
  var
    L: TLength;
  begin
    { zero of anything is no radius }
    L := ComputedLength(V);
    Result := (L.IsFixed and (L.Pixels = 0)) or (L.IsPercent and (L.Percent = 0));
  end;

begin
  if Value = nil then
    Result := False
  else if Value is TCSSValuePair then
    Result := not IsZero(TCSSValuePair(Value).First) or not IsZero(TCSSValuePair(Value).Second)
  else
    Result := not IsZero(Value);
end;

function HasBorderRadius(Style: TComputedStyle): Boolean;
begin
  Result := HasRadius(Style.BorderTopLeftRadius) or HasRadius(Style.BorderTopRightRadius) or
    HasRadius(Style.BorderBottomLeftRadius) or HasRadius(Style.BorderBottomRightRadius);
end;

function RoundedBorderFor(Style: TComputedStyle; const R: TRectF; const SizeForRadii: TPhysicalSize;
  Sides: TBoxSides): TFloatRoundedRect;
var
  Size: TSizeF;
  Zoom: Single;
begin
  { square, until a corner is found to be round }
  Result := TFloatRoundedRect.Create(R);
  if not HasBorderRadius(Style) then
    Exit;
  Size := TSizeF.Create(SizeForRadii.Width.ToFloat, SizeForRadii.Height.ToFloat);
  Zoom := Style.EffectiveZoom;
  { a corner is only there if both of its sides are }
  if [kTopSide, kLeftSide] <= Sides then
    Result.Radii.TopLeft := RadiusOf(Style.BorderTopLeftRadius, Zoom, Size);
  if [kTopSide, kRightSide] <= Sides then
    Result.Radii.TopRight := RadiusOf(Style.BorderTopRightRadius, Zoom, Size);
  if [kBottomSide, kLeftSide] <= Sides then
    Result.Radii.BottomLeft := RadiusOf(Style.BorderBottomLeftRadius, Zoom, Size);
  if [kBottomSide, kRightSide] <= Sides then
    Result.Radii.BottomRight := RadiusOf(Style.BorderBottomRightRadius, Zoom, Size);
  { corners that do not fit are made smaller, all by the same factor }
  Result.ConstrainRadii;
end;

function SnappedRoundedBorder(Style: TComputedStyle; const BorderRect: TPhysicalRect;
  Sides: TBoxSides): TFloatRoundedRect;
begin
  Result := RoundedBorderFor(Style, TRectF.Create(ToPixelSnappedRect(BorderRect)), BorderRect.Size, Sides);
end;

function RoundedBorder(Style: TComputedStyle; const BorderRect: TPhysicalRect): TFloatRoundedRect;
begin
  Result := RoundedBorderFor(Style, BorderRect.ToRectF, BorderRect.Size, kAllSides);
end;

function SnappedRoundedInnerBorder(Style: TComputedStyle; const BorderRect: TPhysicalRect;
  Sides: TBoxSides): TFloatRoundedRect;
var
  W, Outsets: TPhysicalBoxStrut;
begin
  { whole pixels, as borders are drawn }
  W := Style.UsedBorderWidths;
  Outsets := TPhysicalBoxStrut.Create(LayoutUnit(-W.Top.ToInt), LayoutUnit(-W.Right.ToInt),
    LayoutUnit(-W.Bottom.ToInt), LayoutUnit(-W.Left.ToInt));
  Result := SnappedRoundedBorderWithOutsets(Style, BorderRect, Outsets, Sides);
end;

function ToOutsetsF(const S: TPhysicalBoxStrut): TOutsetsF;
begin
  Result := TOutsetsF.TLBR(S.Top.ToFloat, S.Left.ToFloat, S.Bottom.ToFloat, S.Right.ToFloat);
end;

function SnappedRoundedBorderWithOutsets(Style: TComputedStyle; const BorderRect: TPhysicalRect;
  const Outsets: TPhysicalBoxStrut; Sides: TBoxSides): TFloatRoundedRect;
var
  Used: TPhysicalBoxStrut;
  R: TPhysicalRect;
  Around: TFloatRoundedRect;
begin
  { only those sides that are there }
  Used := Outsets;
  if not (kTopSide in Sides) then
    Used.Top := LayoutUnit(0);
  if not (kRightSide in Sides) then
    Used.Right := LayoutUnit(0);
  if not (kBottomSide in Sides) then
    Used.Bottom := LayoutUnit(0);
  if not (kLeftSide in Sides) then
    Used.Left := LayoutUnit(0);
  R := BorderRect;
  R.Expand(Used);
  { further in than the middle gives nothing }
  R.Width := R.Width.ClampNegativeToZero;
  R.Height := R.Height.ClampNegativeToZero;
  Result := TFloatRoundedRect.Create(TRect.Create(R.Left.Round, R.Top.Round,
    SnapSizeToPixelAllowingZero(R.Width, R.Left), SnapSizeToPixelAllowingZero(R.Height, R.Top)));
  { the radii get larger or smaller with the box }
  if HasBorderRadius(Style) then
  begin
    Around := SnappedRoundedBorder(Style, BorderRect, Sides);
    Around.Outset(ToOutsetsF(Used));
    Result.Radii := Around.Radii;
  end;
end;

{ ---- dashes and dots ---------------------------------------------------------------- }

function SelectBestDashGap(StrokeLength, DashLength, GapLength: Single; IsClosed: Boolean): Single;
var
  Available, MinDashes, MaxDashes, MinGaps, MaxGaps, MinGap, MaxGap: Single;
begin
  if IsClosed then
    Available := StrokeLength
  else
    Available := StrokeLength + GapLength;
  { so many dashes fit in at least }
  MinDashes := Floor(Single(Available / Single(DashLength + GapLength)));
  MaxDashes := MinDashes + 1;
  MinGaps := MinDashes;
  MaxGaps := MaxDashes;
  { an open line ends with a dash, so there is one gap less }
  if not IsClosed then
  begin
    MinGaps := MinDashes - 1;
    MaxGaps := MaxDashes - 1;
  end;
  MaxGap := Single(StrokeLength - Single(MaxDashes * DashLength)) / MaxGaps;
  { with no gaps at all the least one would be without end }
  if MinGaps = 0 then
    Exit(MaxGap);
  MinGap := Single(StrokeLength - Single(MinDashes * DashLength)) / MinGaps;
  { the one that is closer to the gap that is wanted }
  if (MaxGap <= 0) or (Abs(Single(MinGap - GapLength)) < Abs(Single(MaxGap - GapLength))) then
    Result := MinGap
  else
    Result := MaxGap;
end;

function StrokeIsDashed(Width: Single; Stroke: TStrokeStyle): Boolean;
begin
  { thin dots are little squares, and that is what dashes are }
  Result := (Stroke = kDashedStroke) or ((Stroke = kDottedStroke) and (Width <= 3));
end;

procedure SetupStroke(var Flags: TPaintFlags; Thickness: Single; Stroke: TStrokeStyle; PathLength: LongInt;
  DashThickness: LongInt; IsClosed: Boolean);
const
  kEpsilon = 1.0e-2;
var
  Width, Dash, Gap, Two, Multiplier, PerDot: Single;
begin
  { how a line begins, for all styles }
  Flags.Paint.Style := kSkStroke;
  Flags.Paint.StrokeWidth := Thickness;
  Flags.Paint.StrokeCap := kSkButtCap;
  { as in Skia, if nothing else is said }
  Flags.Paint.StrokeMiter := 4;
  Flags.Paint.Dash := Default(TSkDash);
  Width := DashThickness;
  if DashThickness = 0 then
    Width := Thickness;
  if StrokeIsDashed(Width, Stroke) then
  begin
    Dash := Width;
    { dots are as far from each other as they are wide }
    Gap := Dash;
    { dashes are longer than wide, and more so for thin lines }
    if Stroke = kDashedStroke then
    begin
      if Width >= 3 then
        Dash := Dash * 2
      else
      begin
        Dash := Dash * 3;
        Gap := Gap * 2;
      end;
    end;
    { too short for more than one }
    if PathLength <= Single(Dash * 2) then
      Exit;
    Two := 2 * Dash + Gap;
    { a closed line has a gap behind the second one too }
    if IsClosed then
      Two := Two + Gap;
    { two dashes with one gap, made smaller until they fit }
    if PathLength <= Two then
    begin
      Multiplier := PathLength / Two;
      Flags.Paint.Dash.Init([Single(Dash * Multiplier), Single(Gap * Multiplier)], 0);
      Exit;
    end;
    { a gap that lets the line end with a whole dash }
    if Stroke = kDashedStroke then
      Gap := SelectBestDashGap(PathLength, Dash, Gap, IsClosed);
    Flags.Paint.Dash.Init([Dash, Gap], 0);
  end
  else if Stroke = kDottedStroke then
  begin
    { dashes of no length, of which the round ends are the dots }
    Flags.Paint.StrokeCap := kSkRoundCap;
    PerDot := Width * 2;
    if PathLength < PerDot then
    begin
      { there is room for only one }
      Flags.Paint.Dash.Init([0, PerDot], 0);
      Exit;
    end;
    Gap := SelectBestDashGap(PathLength, Width, Width, IsClosed);
    { a little less than the exact gap, so that the last dot is not lost }
    Flags.Paint.Dash.Init([0, Single(Single(Gap + Width) - Single(kEpsilon))], 0);
  end;
end;

{ dashes do not end with the line, so what is missing at the ends of thin ones is drawn by itself }
procedure EnforceDotsAtEndpoints(Context: TPaintRecorder; var A, B: TPointF; PathLength, Width: LongInt;
  const Color: TColor; IsVertical: Boolean);
var
  Mod4, Mod6, StartGrowth, StartOffset, EndGrowth: LongInt;
  UseStart, UseEnd: Boolean;
  Flags: TPaintFlags;
begin
  { which pixels are missing depends on how long the line is }
  Mod4 := PathLength mod 4;
  Mod6 := PathLength mod 6;
  { whether one is drawn at the start or the end, and by how much it is larger }
  UseStart := False;
  UseEnd := False;
  StartGrowth := 0;
  StartOffset := 0;
  EndGrowth := 0;
  { these numbers are for lines that are 1, 2 or 3 pixels wide }
  if ((Width = 1) and (PathLength mod 2 = 0)) or ((Width = 3) and (Mod6 = 0)) then
  begin
    UseStart := True;
    StartGrowth := 1;
    StartOffset := 1;
  end;
  if ((Width = 2) and (Mod4 in [0, 1])) or ((Width = 3) and (Mod6 in [1, 2])) then
  begin
    UseStart := True;
    StartOffset := -1;
  end;
  if ((Width = 2) and (Mod4 = 0)) or ((Width = 3) and (Mod6 = 1)) then
    UseEnd := True;
  if ((Width = 2) and (Mod4 = 3)) or ((Width = 3) and (Mod6 in [4, 5])) then
  begin
    UseStart := True;
    StartOffset := 1;
  end;
  if (Width = 3) and (Mod6 = 5) then
    UseEnd := True
  else if (Width = 3) and (Mod6 = 0) then
  begin
    UseEnd := True;
    EndGrowth := 1;
  end;
  Flags := TPaintFlags.Make(Color.ToSkColor4f, False);
  { the line itself then begins behind what is drawn here }
  if UseStart then
    if IsVertical then
    begin
      Context.DrawRect(TSkRect.MakeLTRB(A.X - Width div 2, A.Y, A.X + Width - Width div 2,
        A.Y + Width + StartGrowth), Flags);
      A.Y := A.Y + (2 * Width + StartOffset);
    end
    else
    begin
      Context.DrawRect(TSkRect.MakeLTRB(A.X, A.Y - Width div 2, A.X + Width + StartGrowth,
        A.Y + Width - Width div 2), Flags);
      A.X := A.X + (2 * Width + StartOffset);
    end;
  { and ends before it }
  if UseEnd then
    if IsVertical then
    begin
      Context.DrawRect(TSkRect.MakeLTRB(B.X - Width div 2, B.Y - Width - EndGrowth, B.X + Width - Width div 2,
        B.Y), Flags);
      B.Y := B.Y - (Width + EndGrowth + 1);
    end
    else
    begin
      Context.DrawRect(TSkRect.MakeLTRB(B.X - Width - EndGrowth, B.Y - Width div 2, B.X,
        B.Y + Width - Width div 2), Flags);
      B.X := B.X - (Width + EndGrowth + 1);
    end;
end;

procedure DrawLineWithStyle(Context: TPaintRecorder; const A, B: TPoint; const Color: TColor; Thickness: Single;
  Stroke: TStrokeStyle);
var
  IsVertical: Boolean;
  Width, Len: LongInt;
  Flags: TPaintFlags;
  P1, P2: TPointF;
begin
  IsVertical := A.X = B.X;
  Width := RoundHalfUp(Thickness);
  { one of both is 0 }
  Len := (B.X - A.X) + (B.Y - A.Y);
  Flags := MakeStrokeFlags(Color, Thickness);
  SetupStroke(Flags, Thickness, Stroke, Len, Width, False);
  P1 := TPointF.Create(A);
  P2 := TPointF.Create(B);
  { at each end there is half a dot, so round dots move in by that }
  if Stroke = kDottedStroke then
    if StrokeIsDashed(Width, Stroke) then
      EnforceDotsAtEndpoints(Context, P1, P2, Len, Width, Color, IsVertical)
    else if IsVertical then
    begin
      P1.Y := P1.Y + Width / Single(2);
      P2.Y := P2.Y - Width / Single(2);
    end
    else
    begin
      P1.X := P1.X + Width / Single(2);
      P2.X := P2.X - Width / Single(2);
    end;
  { the middle of a line of an odd width is between pixels }
  if Odd(Width) then
    if IsVertical then
    begin
      P1.X := P1.X + 0.5;
      P2.X := P2.X + 0.5;
    end
    else
    begin
      P1.Y := P1.Y + 0.5;
      P2.Y := P2.Y + 0.5;
    end;
  Context.DrawLine(TSkPoint.Make(P1.X, P1.Y), TSkPoint.Make(P2.X, P2.Y), Flags);
end;

{ ---- one straight side --------------------------------------------------------------- }

procedure DrawLineForBoxSide(Context: TPaintRecorder; X1, Y1, X2, Y2: LongInt; Side: TBoxSide; const Color: TColor;
  Style: TBorderStyle; Adjacent1, Adjacent2: LongInt); forward;

procedure DrawDashedOrDottedBoxSide(Context: TPaintRecorder; X1, Y1, X2, Y2: LongInt; Side: TBoxSide;
  const Color: TColor; Thickness: LongInt; Style: TBorderStyle);
var
  Middle: LongInt;
  Stroke: TStrokeStyle;
begin
  Stroke := kDottedStroke;
  if Style = kDashedBorder then
    Stroke := kDashedStroke;
  { the line goes through the middle of the side }
  if Side in [kTopSide, kBottomSide] then
  begin
    Middle := Y1 + Thickness div 2;
    DrawLineWithStyle(Context, TPoint.Create(X1, Middle), TPoint.Create(X2, Middle), Color, Thickness, Stroke);
  end
  else
  begin
    Middle := X1 + Thickness div 2;
    DrawLineWithStyle(Context, TPoint.Create(Middle, Y1), TPoint.Create(Middle, Y2), Color, Thickness, Stroke);
  end;
end;

function DarkenBoxSide(Side: TBoxSide; Style: TBorderStyle): Boolean;
begin
  { the light comes from the upper left }
  Result := (Side in [kTopSide, kLeftSide]) = (Style = kInsetBorder);
end;

{ how light a colour is to the eye }
function RelativeLuminance(const Color: TColor): Single;

  function Linearize(C: Single): Single;
  begin
    { from sRGB to amounts of light }
    if C <= Single(0.04045) then
      Result := C / Single(12.92)
    else
      Result := PowF(Single(C + Single(0.055)) / Single(1.055), 2.4);
  end;

var
  R, G, B: Single;
begin
  { the eye sees green best }
  R := Single(0.2126) * Linearize(Color.ToSkColor4f.R);
  G := Single(0.7152) * Linearize(Color.ToSkColor4f.G);
  B := Single(0.0722) * Linearize(Color.ToSkColor4f.B);
  Result := Single(R + G) + B;
end;

function ContrastRatio(const A, B: TColor): Single;
var
  LA, LB: Single;
begin
  { a little light is always there }
  LA := RelativeLuminance(A) + Single(0.05);
  LB := RelativeLuminance(B) + Single(0.05);
  if LA > LB then
    Result := LA / LB
  else
    Result := LB / LA;
end;

function InsetOutsetColor(IsDark: Boolean; const Color: TColor): TColor;
const
  kMinimumContrast = 1.75;
begin
  { the dark side }
  if IsDark then
    Exit(Color.Dark);
  { light enough to look different from the dark side }
  if (Color.ToSkColor4f.R >= Single(150 / 255)) or (Color.ToSkColor4f.G >= Single(92 / 255)) then
    Exit(Color);
  { a color that is nearly black is made lighter instead }
  if ContrastRatio(Color, Color.Dark) < kMinimumContrast then
    Result := Color.Light
  else
    Result := Color;
end;

function BigPart(Width, Divisor: LongInt): LongInt;
begin
  { rounded away from 0 }
  if Width > 0 then
    Result := (Width + 1) div Divisor
  else
    Result := (Width - 1) div Divisor;
end;

procedure DrawDoubleBoxSide(Context: TPaintRecorder; X1, Y1, X2, Y2, Len: LongInt; Side: TBoxSide;
  const Color: TColor; Thickness, Adjacent1, Adjacent2: LongInt);
var
  Third, Big1, Big2, Outer1, Outer2, Inner1, Inner2: LongInt;
begin
  Third := (Thickness + 1) div 3;
  { without corners two rectangles are enough }
  if (Adjacent1 = 0) and (Adjacent2 = 0) then
  begin
    if Side in [kTopSide, kBottomSide] then
    begin
      Context.FillRect(TRect.Create(X1, Y1, Len, Third), Color);
      Context.FillRect(TRect.Create(X1, Y2 - Third, Len, Third), Color);
    end
    else
    begin
      Context.FillRect(TRect.Create(X1, Y1, Third, Len), Color);
      Context.FillRect(TRect.Create(X2 - Third, Y1, Third, Len), Color);
    end;
    Exit;
  end;
  { how the thirds share the corners with the sides beside them }
  Big1 := BigPart(Adjacent1, 3);
  Big2 := BigPart(Adjacent2, 3);
  Outer1 := Max((-Adjacent1 * 2 + 1) div 3, 0);
  Outer2 := Max((-Adjacent2 * 2 + 1) div 3, 0);
  Inner1 := Max((Adjacent1 * 2 + 1) div 3, 0);
  Inner2 := Max((Adjacent2 * 2 + 1) div 3, 0);
  { the outer line, and then the inner one }
  case Side of
    kTopSide:
      begin
        DrawLineForBoxSide(Context, X1 + Outer1, Y1, X2 - Outer2, Y1 + Third, Side, Color, kSolidBorder, Big1, Big2);
        DrawLineForBoxSide(Context, X1 + Inner1, Y2 - Third, X2 - Inner2, Y2, Side, Color, kSolidBorder, Big1, Big2);
      end;
    kLeftSide:
      begin
        DrawLineForBoxSide(Context, X1, Y1 + Outer1, X1 + Third, Y2 - Outer2, Side, Color, kSolidBorder, Big1, Big2);
        DrawLineForBoxSide(Context, X2 - Third, Y1 + Inner1, X2, Y2 - Inner2, Side, Color, kSolidBorder, Big1, Big2);
      end;
    kBottomSide:
      begin
        DrawLineForBoxSide(Context, X1 + Inner1, Y1, X2 - Inner2, Y1 + Third, Side, Color, kSolidBorder, Big1, Big2);
        DrawLineForBoxSide(Context, X1 + Outer1, Y2 - Third, X2 - Outer2, Y2, Side, Color, kSolidBorder, Big1, Big2);
      end;
    kRightSide:
      begin
        DrawLineForBoxSide(Context, X1, Y1 + Inner1, X1 + Third, Y2 - Inner2, Side, Color, kSolidBorder, Big1, Big2);
        DrawLineForBoxSide(Context, X2 - Third, Y1 + Outer1, X2, Y2 - Outer2, Side, Color, kSolidBorder, Big1, Big2);
      end;
  end;
end;

procedure DrawRidgeOrGrooveBoxSide(Context: TPaintRecorder; X1, Y1, X2, Y2: LongInt; Side: TBoxSide;
  const Color: TColor; Style: TBorderStyle; Adjacent1, Adjacent2: LongInt);
var
  S1, S2: TBorderStyle;
  Big1, Big2, Half1, Half2, Middle: LongInt;
begin
  { which half is the dark one }
  if Style = kGrooveBorder then
  begin
    S1 := kInsetBorder;
    S2 := kOutsetBorder;
  end
  else
  begin
    S1 := kOutsetBorder;
    S2 := kInsetBorder;
  end;
  Big1 := BigPart(Adjacent1, 2);
  Big2 := BigPart(Adjacent2, 2);
  Half1 := Adjacent1 div 2;
  Half2 := Adjacent2 div 2;
  { the outer half, and then the inner one }
  case Side of
    kTopSide:
      begin
        Middle := (Y1 + Y2 + 1) div 2;
        DrawLineForBoxSide(Context, X1 + Max(-Adjacent1, 0) div 2, Y1, X2 - Max(-Adjacent2, 0) div 2, Middle, Side,
          Color, S1, Big1, Big2);
        DrawLineForBoxSide(Context, X1 + Max(Adjacent1 + 1, 0) div 2, Middle, X2 - Max(Adjacent2 + 1, 0) div 2, Y2,
          Side, Color, S2, Half1, Half2);
      end;
    kLeftSide:
      begin
        Middle := (X1 + X2 + 1) div 2;
        DrawLineForBoxSide(Context, X1, Y1 + Max(-Adjacent1, 0) div 2, Middle, Y2 - Max(-Adjacent2, 0) div 2, Side,
          Color, S1, Big1, Big2);
        DrawLineForBoxSide(Context, Middle, Y1 + Max(Adjacent1 + 1, 0) div 2, X2, Y2 - Max(Adjacent2 + 1, 0) div 2,
          Side, Color, S2, Half1, Half2);
      end;
    kBottomSide:
      begin
        Middle := (Y1 + Y2 + 1) div 2;
        DrawLineForBoxSide(Context, X1 + Max(Adjacent1, 0) div 2, Y1, X2 - Max(Adjacent2, 0) div 2, Middle, Side,
          Color, S2, Big1, Big2);
        DrawLineForBoxSide(Context, X1 + Max(-Adjacent1 + 1, 0) div 2, Middle, X2 - Max(-Adjacent2 + 1, 0) div 2, Y2,
          Side, Color, S1, Half1, Half2);
      end;
    kRightSide:
      begin
        Middle := (X1 + X2 + 1) div 2;
        DrawLineForBoxSide(Context, X1, Y1 + Max(Adjacent1, 0) div 2, Middle, Y2 - Max(Adjacent2, 0) div 2, Side,
          Color, S2, Big1, Big2);
        DrawLineForBoxSide(Context, Middle, Y1 + Max(-Adjacent1 + 1, 0) div 2, X2, Y2 - Max(-Adjacent2 + 1, 0) div 2,
          Side, Color, S1, Half1, Half2);
      end;
  end;
end;

procedure DrawSolidBoxSide(Context: TPaintRecorder; X1, Y1, X2, Y2: LongInt; Side: TBoxSide; const Color: TColor;
  Adjacent1, Adjacent2: LongInt);
var
  Path: TSkPathBuilder;
begin
  { a rectangle, if nothing joins at an angle }
  if (Adjacent1 = 0) and (Adjacent2 = 0) then
  begin
    Context.FillRect(TRect.Create(X1, Y1, X2 - X1, Y2 - Y1), Color);
    Exit;
  end;
  { four corners: one end is slanted where the other side begins }
  case Side of
    kTopSide:
      begin
        Path.MoveTo(X1 + Max(-Adjacent1, 0), Y1);
        Path.LineTo(X1 + Max(Adjacent1, 0), Y2);
        Path.LineTo(X2 - Max(Adjacent2, 0), Y2);
        Path.LineTo(X2 - Max(-Adjacent2, 0), Y1);
      end;
    kBottomSide:
      begin
        Path.MoveTo(X1 + Max(Adjacent1, 0), Y1);
        Path.LineTo(X1 + Max(-Adjacent1, 0), Y2);
        Path.LineTo(X2 - Max(-Adjacent2, 0), Y2);
        Path.LineTo(X2 - Max(Adjacent2, 0), Y1);
      end;
    kLeftSide:
      begin
        Path.MoveTo(X1, Y1 + Max(-Adjacent1, 0));
        Path.LineTo(X1, Y2 - Max(-Adjacent2, 0));
        Path.LineTo(X2, Y2 - Max(Adjacent2, 0));
        Path.LineTo(X2, Y1 + Max(Adjacent1, 0));
      end;
    kRightSide:
      begin
        Path.MoveTo(X1, Y1 + Max(Adjacent1, 0));
        Path.LineTo(X1, Y2 - Max(Adjacent2, 0));
        Path.LineTo(X2, Y2 - Max(-Adjacent2, 0));
        Path.LineTo(X2, Y1 + Max(-Adjacent1, 0));
      end;
  end;
  Context.FillPath(Path.Detach, Color);
end;

procedure DrawLineForBoxSide(Context: TPaintRecorder; X1, Y1, X2, Y2: LongInt; Side: TBoxSide; const Color: TColor;
  Style: TBorderStyle; Adjacent1, Adjacent2: LongInt);
var
  Thickness, Len: LongInt;
begin
  { how long the line is, and how wide }
  if Side in [kTopSide, kBottomSide] then
  begin
    Thickness := Y2 - Y1;
    Len := X2 - X1;
  end
  else
  begin
    Thickness := X2 - X1;
    Len := Y2 - Y1;
  end;
  { nothing to draw }
  if (Len <= 0) or (Thickness <= 0) then
    Exit;
  Style := EffectiveBorderStyle(Style, Thickness);
  case Style of
    kDottedBorder, kDashedBorder:
      DrawDashedOrDottedBoxSide(Context, X1, Y1, X2, Y2, Side, Color, Thickness, Style);
    kDoubleBorder:
      DrawDoubleBoxSide(Context, X1, Y1, X2, Y2, Len, Side, Color, Thickness, Adjacent1, Adjacent2);
    kRidgeBorder, kGrooveBorder:
      DrawRidgeOrGrooveBoxSide(Context, X1, Y1, X2, Y2, Side, Color, Style, Adjacent1, Adjacent2);
    { both are solid, only lighter or darker }
    kInsetBorder, kOutsetBorder:
      DrawSolidBoxSide(Context, X1, Y1, X2, Y2, Side, InsetOutsetColor(DarkenBoxSide(Side, Style), Color),
        Adjacent1, Adjacent2);
    kSolidBorder:
      DrawSolidBoxSide(Context, X1, Y1, X2, Y2, Side, Color, Adjacent1, Adjacent2);
  end;
end;

procedure DrawBoxSide(Context: TPaintRecorder; const EdgeRect: TRect; Side: TBoxSide; const Color: TColor;
  Style: TBorderStyle);
begin
  if Style > kHiddenBorder then
    DrawLineForBoxSide(Context, EdgeRect.X, EdgeRect.Y, EdgeRect.Right, EdgeRect.Bottom, Side, Color, Style, 0, 0);
end;

{ ---- the line between two sides ------------------------------------------------------ }

{ False if the lines never meet }
function Intersection(const A1, A2, B1, B2: TPointF; out P: TPointF): Boolean;

  function Cross(const U, V: TPointF): Double;
  begin
    Result := Double(U.X) * V.Y - Double(U.Y) * V.X;
  end;

var
  A, B: TPointF;
  Denominator, T: Single;
begin
  A := A2 - A1;
  B := B2 - B1;
  Denominator := Cross(A, B);
  Result := Denominator <> 0;
  if not Result then
    Exit;
  { how far along the first line they meet }
  T := Cross(B1 - A1, B) / Denominator;
  P := A1 + TPointF.Create(A.X * T, A.Y * T);
end;

{ leaves P as it is if they don't meet }
procedure FindIntersection(const A1, A2, B1, B2: TPointF; var P: TPointF);
var
  Q: TPointF;
begin
  if Intersection(A1, A2, B1, B2, Q) then
    P := Q;
end;

{ a point as Skia has it }
function Sk(const P: TPointF): TSkPoint; inline;
begin
  Result := TSkPoint.Make(P.X, P.Y);
end;

procedure ClipPolygon(Context: TPaintRecorder; const Points: array of TPointF; AntiAlias: Boolean);
var
  Path: TSkPathBuilder;
  I: LongInt;
begin
  { a closed path through all points }
  Path.MoveTo(Sk(Points[0]));
  for I := 1 to High(Points) do
    Path.LineTo(Sk(Points[I]));
  Context.ClipPath(Path.Detach, AntiAlias);
end;

{ ---- all sides ------------------------------------------------------------------------ }

type
  { how two sides meet: not at an angle, with smooth edges, or with hard ones }
  TMiter = (kNoMiter, kSoftMiter, kHardMiter);

  { sides that let the same amount through }
  TOpacityGroup = record
    Sides: array[0..3] of TBoxSide;
    Count: LongInt;
    Edges: TBoxSides;
    Alpha: Single;
  end;

  TBorderPainter = class
  private
    FContext: TPaintRecorder;
    FBorderRect: TPhysicalRect;
    { only for outlines, which are outside of the box }
    FOuterOutsets: TPhysicalBoxStrut;
    FStyle: TComputedStyle;
    FBleed: TBleedAvoidance;
    FSides: TBoxSides;
    { the outer and the inner side of the border }
    FOuter, FInner: TFloatRoundedRect;
    FEdges: TBorderEdges;
    { how many sides can be seen, the first of them, and which }
    FVisibleCount: LongInt;
    FFirstVisible: TBoxSide;
    FVisible: TBoxSides;
    { what all visible sides have in common }
    FIsUniformStyle, FIsUniformWidth, FIsUniformColor, FIsRounded, FHasTransparency: Boolean;
    { weakest first }
    FGroups: array[0..3] of TOpacityGroup;
    FGroupCount: LongInt;
    { finds out what the sides have in common }
    procedure ComputeProperties;
    { the same, and where the border is }
    procedure InitFromEdges;
    { a ring between two round rectangles, with a clip if the background needs it }
    procedure DrawBleedAdjustedDRRect(const Outer, Inner: TFloatRoundedRect; const Color: TColor);
    { all sides of it at once }
    procedure DrawDoubleBorder;
    { False: it needs to be drawn side by side }
    function PaintFast: Boolean;
    { sides that let light through are drawn in layers }
    procedure BuildOpacityGroups;
    { gives those that are done }
    function PaintOpacityGroup(Index: LongInt; EffectiveOpacity: Single): TBoxSides;
    { one side, in its color }
    procedure PaintSide(Side: TBoxSide; Alpha: Single; Done: TBoxSides);
    { is there no edge to be seen between both? }
    function ColorsMatchAtCorner(Side, Adjacent: TBoxSide): Boolean;
    function ComputeMiter(Side, Adjacent: TBoxSide; Done: TBoxSides): TMiter;
    { with the sides that it meets at its ends }
    procedure PaintOneSide(const SideRect: TRect; Side, Adjacent1, Adjacent2: TBoxSide; IsCurved: Boolean;
      const Color: TColor; Done: TBoxSides);
    { a side that goes around corners }
    procedure DrawCurvedSide(BorderThickness, StrokeThickness: LongInt; Side: TBoxSide; const Color: TColor;
      Style: TBorderStyle);
    procedure DrawCurvedDashes(BorderThickness, StrokeThickness: LongInt; const Color: TColor; Style: TBorderStyle);
    procedure DrawCurvedDouble(const Color: TColor);
    procedure DrawCurvedRidgeOrGroove(Side: TBoxSide; const Color: TColor; Style: TBorderStyle);
    { what does not belong to this side is cut off }
    procedure ClipSidePolygon(Side: TBoxSide; First, Second: TMiter);
    { where the lines of a double border end }
    function DoubleStripeOutsets(IsOuter: Boolean): TPhysicalBoxStrut;
    { the middle of the border, for dashes and ridges }
    function CenterOutsets: TPhysicalBoxStrut;
  public
    constructor Create(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
      Bleed: TBleedAvoidance; Sides: TBoxSides);
    constructor CreateOutline(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
      Width: LongInt; const InnerOutsets: TPhysicalBoxStrut);
    procedure MakeBlack;
    { the border as it is }
    procedure Paint;
  end;

const
  { which one is drawn first where they meet: those that hide more come later }
  kStylePriority: array[TBorderStyle] of LongInt = (0, 0, 2, 2, 2, 2, 1, 1, 3, 1);
  kSidePriority: array[TBoxSide] of LongInt = (0, 2, 1, 3);

constructor TBorderPainter.Create(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Bleed: TBleedAvoidance; Sides: TBoxSides);
begin
  inherited Create;
  FContext := Context;
  FBorderRect := BorderRect;
  FStyle := Style;
  FBleed := Bleed;
  FSides := Sides;
  FEdges := BorderEdgesOf(Style, Sides);
  InitFromEdges;
end;

constructor TBorderPainter.CreateOutline(Context: TPaintRecorder; const BorderRect: TPhysicalRect;
  Style: TComputedStyle; Width: LongInt; const InnerOutsets: TPhysicalBoxStrut);
var
  Edge: TBorderEdge;
  Side: TBoxSide;
  Around: TLayoutUnit;
begin
  inherited Create;
  FContext := Context;
  FBorderRect := BorderRect;
  FStyle := Style;
  FBleed := kBleedNone;
  { an outline has always four sides that are the same }
  FSides := kAllSides;
  Around := LayoutUnit(Width);
  FOuterOutsets := InnerOutsets + TPhysicalBoxStrut.Create(Around, Around, Around, Around);
  Edge := TBorderEdge.Create(Width,
    { without a color it is that of the text }
    ResolveColor(Style.OutlineColor, ResolveColor(Style.Color, TColor.FromRGB(0, 0, 0))),
    BorderStyleOf(Style.OutlineStyle));
  for Side in kAllSides do
    FEdges[Side] := Edge;
  ComputeProperties;
  FOuter := SnappedRoundedBorderWithOutsets(Style, BorderRect, FOuterOutsets);
  FIsRounded := FOuter.IsRounded;
  FInner := SnappedRoundedBorderWithOutsets(Style, BorderRect, InnerOutsets);
end;

procedure TBorderPainter.MakeBlack;
var
  Side: TBoxSide;
begin
  { for a mask only the place matters, and not the color }
  for Side in kAllSides do
    FEdges[Side] := TBorderEdge.Create(FEdges[Side].Width, TColor.FromRGB(0, 0, 0), FEdges[Side].Style,
      FEdges[Side].UsedWidth > 0);
  InitFromEdges;
end;

procedure TBorderPainter.ComputeProperties;
var
  Side: TBoxSide;
begin
  FVisibleCount := 0;
  FVisible := [];
  FFirstVisible := kTopSide;
  FIsUniformStyle := True;
  FIsUniformWidth := True;
  FIsUniformColor := True;
  FHasTransparency := False;
  for Side := kTopSide to kLeftSide do
  begin
    if not FEdges[Side].ShouldRender then
    begin
      { it has a width, so the border is not the same all around }
      if FEdges[Side].PresentButInvisible then
      begin
        FIsUniformWidth := False;
        FIsUniformColor := False;
      end;
      Continue;
    end;
    Inc(FVisibleCount);
    Include(FVisible, Side);
    if not FEdges[Side].Color.IsOpaque then
      FHasTransparency := True;
    { all others are compared with the first }
    if FVisibleCount = 1 then
    begin
      FFirstVisible := Side;
      Continue;
    end;
    if FEdges[Side].Style <> FEdges[FFirstVisible].Style then
      FIsUniformStyle := False;
    if FEdges[Side].Width <> FEdges[FFirstVisible].Width then
      FIsUniformWidth := False;
    if FEdges[Side].Color <> FEdges[FFirstVisible].Color then
      FIsUniformColor := False;
  end;
end;

procedure TBorderPainter.InitFromEdges;
var
  MaxWidth, MaxHeight: LongInt;
begin
  ComputeProperties;
  if FVisible = [] then
    Exit;
  FOuter := SnappedRoundedBorder(FStyle, FBorderRect, FSides);
  FInner := SnappedRoundedInnerBorder(FStyle, FBorderRect, FSides);
  { a border is never wider than its box }
  MaxWidth := Trunc(FOuter.Rect.Width);
  MaxHeight := Trunc(FOuter.Rect.Height);
  FEdges[kTopSide].ClampWidth(MaxHeight);
  FEdges[kRightSide].ClampWidth(MaxWidth);
  FEdges[kBottomSide].ClampWidth(MaxHeight);
  FEdges[kLeftSide].ClampWidth(MaxWidth);
  FIsRounded := FOuter.IsRounded;
end;

procedure TBorderPainter.DrawBleedAdjustedDRRect(const Outer, Inner: TFloatRoundedRect; const Color: TColor);
var
  Path: TSkPathBuilder;
  Square: TFloatRoundedRect;
begin
  if FBleed = kBleedClipLayer then
  begin
    { a clip is there already, so all outside of the inner side can be filled }
    Path.FillType := kSkInverseWinding;
    Path.AddRRect(Inner.ToSkRRect);
    FContext.FillPath(Path.Detach, Color);
  end
  { the clip has made the corners already, so they are filled as squares }
  else if (FBleed = kBleedClipOnly) and Outer.IsRounded then
  begin
    Square := TFloatRoundedRect.Create(Outer.Rect);
    FContext.FillDRRect(Square, Inner, Color);
  end
  else
    FContext.FillDRRect(Outer, Inner, Color);
end;

function TBorderPainter.DoubleStripeOutsets(IsOuter: Boolean): TPhysicalBoxStrut;

  function Stripe(Side: TBoxSide): TLayoutUnit;
  begin
    { from the outer side to the end of the stripe }
    if IsOuter then
      Result := LayoutUnit(FEdges[Side].OuterStripeWidth)
    else
      Result := LayoutUnit(FEdges[Side].InnerStripeWidth);
  end;

begin
  Result := FOuterOutsets - TPhysicalBoxStrut.Create(Stripe(kTopSide), Stripe(kRightSide), Stripe(kBottomSide),
    Stripe(kLeftSide));
end;

function TBorderPainter.CenterOutsets: TPhysicalBoxStrut;

  function Half(Side: TBoxSide): TLayoutUnit;
  begin
    { half of each side }
    Result := LayoutUnit(FEdges[Side].UsedWidth div 2);
  end;

begin
  Result := FOuterOutsets - TPhysicalBoxStrut.Create(Half(kTopSide), Half(kRightSide), Half(kBottomSide),
    Half(kLeftSide));
end;

procedure TBorderPainter.DrawDoubleBorder;
var
  IsSquare: Boolean;
  Third: TFloatRoundedRect;
  Color: TColor;
begin
  Color := FEdges[FFirstVisible].Color;
  { thirds of square corners stay square }
  IsSquare := not FOuter.IsRounded and not FInner.IsRounded;
  Third := SnappedRoundedBorderWithOutsets(FStyle, FBorderRect, DoubleStripeOutsets(True), FSides);
  if IsSquare then
    Third := TFloatRoundedRect.Create(Third.Rect);
  { from the outer side to the first third }
  DrawBleedAdjustedDRRect(FOuter, Third, Color);
  { and from the second third to the inner side }
  Third := SnappedRoundedBorderWithOutsets(FStyle, FBorderRect, DoubleStripeOutsets(False), FSides);
  if IsSquare then
    Third := TFloatRoundedRect.Create(Third.Rect);
  FContext.FillDRRect(Third, FInner, Color);
end;

function SideRectOf(const Outer: TRect; Side: TBoxSide; Width: LongInt): TRect;
begin
  Result := Outer;
  case Side of
    { a strip along one side of the box }
    kTopSide: Result.Height := Width;
    kLeftSide: Result.Width := Width;
    kBottomSide: Result := TRect.Create(Outer.X, Outer.Bottom - Width, Outer.Width, Width);
    kRightSide: Result := TRect.Create(Outer.Right - Width, Outer.Y, Width, Outer.Height);
  end;
end;

{ all at once, for borders that are the same on all sides }
function TBorderPainter.PaintFast: Boolean;
var
  Style: TBorderStyle;
  Color: TColor;
  Width: LongInt;
  R: TRectF;
  Side: TBoxSide;
  Path: TSkPathBuilder;
begin
  Result := False;
  { different sides, or corners that do not fit }
  if not FIsUniformColor or not FIsUniformStyle or not FInner.IsRenderable then
    Exit;
  Style := FEdges[FFirstVisible].Style;
  Color := FEdges[FFirstVisible].Color;
  { others are lighter and darker on some sides }
  if not (Style in [kSolidBorder, kDoubleBorder]) then
    Exit;
  if FVisible = kAllSides then
  begin
    if Style = kDoubleBorder then
      DrawDoubleBorder
    { four lines are one rectangle with a thick line }
    else if FIsUniformWidth and not FOuter.IsRounded then
    begin
      Width := FEdges[FFirstVisible].Width;
      R := TRectF.Create(ToRoundedRect(FOuter.Rect));
      R.Outset(-Width / Single(2));
      FContext.StrokeRect(R, Color, Width);
    end
    else
      DrawBleedAdjustedDRRect(FOuter, FInner, Color);
    Exit(True);
  end;
  { some sides are missing: all others in one path, so that corners do not get twice the color }
  if (Style = kSolidBorder) and not FOuter.IsRounded and FHasTransparency then
  begin
    for Side := kTopSide to kLeftSide do
      if FEdges[Side].ShouldRender then
        Path.AddRect(ToSkRect(SideRectOf(ToRoundedRect(FOuter.Rect), Side, FEdges[Side].Width)));
    FContext.FillPath(Path.Detach, Color);
    Result := True;
  end;
end;

procedure TBorderPainter.Paint;
var
  IsClipped: Boolean;
begin
  if (FVisibleCount = 0) or FOuter.Rect.IsEmpty then
    Exit;
  if PaintFast then
    Exit;
  IsClipped := FOuter.IsRounded;
  { nothing goes over the round corners }
  if IsClipped then
  begin
    FContext.Save;
    if not BleedAvoidanceIsClipping(FBleed) then
      FContext.ClipRounded(FOuter);
    { and nothing goes into the box }
    if FInner.IsRenderable and not FInner.IsEmpty then
      FContext.ClipOutRounded(FInner);
  end;
  { side by side, with those together that let the same amount of light through }
  BuildOpacityGroups;
  PaintOpacityGroup(0, 1);
  if IsClipped then
    FContext.Restore;
end;

procedure TBorderPainter.BuildOpacityGroups;
var
  Sorted: array[0..3] of TBoxSide;
  Count, I: LongInt;
  Side: TBoxSide;
  Alpha, Current: Single;

  function IsBefore(A, B: TBoxSide): Boolean;
  begin
    { those that let more light through come first }
    if FEdges[A].Color.Alpha <> FEdges[B].Color.Alpha then
      Exit(FEdges[A].Color.Alpha < FEdges[B].Color.Alpha);
    if kStylePriority[FEdges[A].Style] <> kStylePriority[FEdges[B].Style] then
      Exit(kStylePriority[FEdges[A].Style] < kStylePriority[FEdges[B].Style]);
    Result := kSidePriority[A] < kSidePriority[B];
  end;

begin
  Count := 0;
  for Side := kTopSide to kLeftSide do
    if Side in FVisible then
    begin
      { put in at the right place }
      I := Count;
      while (I > 0) and IsBefore(Side, Sorted[I - 1]) do
      begin
        Sorted[I] := Sorted[I - 1];
        Dec(I);
      end;
      Sorted[I] := Side;
      Inc(Count);
    end;
  FGroupCount := 0;
  Current := 0;
  for I := 0 to Count - 1 do
  begin
    Alpha := FEdges[Sorted[I]].Color.Alpha;
    { a new group begins }
    if Alpha <> Current then
    begin
      FGroups[FGroupCount].Count := 0;
      FGroups[FGroupCount].Edges := [];
      FGroups[FGroupCount].Alpha := Alpha;
      Inc(FGroupCount);
      Current := Alpha;
    end;
    FGroups[FGroupCount - 1].Sides[FGroups[FGroupCount - 1].Count] := Sorted[I];
    Inc(FGroups[FGroupCount - 1].Count);
    Include(FGroups[FGroupCount - 1].Edges, Sorted[I]);
  end;
end;

function TBorderPainter.PaintOpacityGroup(Index: LongInt; EffectiveOpacity: Single): TBoxSides;
var
  Group, I: LongInt;
  Alpha: Single;
  NeedsLayer: Boolean;
begin
  { what is not to be seen is done }
  if Index >= FGroupCount then
    Exit(kAllSides - FVisible);
  { the groups are within each other, the strongest around all }
  Group := FGroupCount - Index - 1;
  { what the layers around it have done already is taken out }
  Alpha := FGroups[Group].Alpha / EffectiveOpacity;
  { only where sides of the group could overlap each other, or others are within }
  NeedsLayer := (FGroups[Group].Alpha <> 1) and
    (((FGroups[Group].Edges * [kTopSide, kBottomSide] <> []) and
    (FGroups[Group].Edges * [kLeftSide, kRightSide] <> [])) or (Index + 1 < FGroupCount));
  if NeedsLayer then
  begin
    FContext.BeginLayer(Alpha);
    EffectiveOpacity := FGroups[Group].Alpha;
    Alpha := 1;
  end;
  { the weaker ones first, as the stronger ones hide them at corners }
  Result := PaintOpacityGroup(Index + 1, EffectiveOpacity);
  for I := 0 to FGroups[Group].Count - 1 do
  begin
    PaintSide(FGroups[Group].Sides[I], Alpha, Result);
    Include(Result, FGroups[Group].Sides[I]);
  end;
  if NeedsLayer then
    FContext.EndLayer;
end;

procedure TBorderPainter.PaintSide(Side: TBoxSide; Alpha: Single; Done: TBoxSides);
var
  Color: TColor;
  SideRect: TRect;
  IsCurved: Boolean;

  function Arcs(const A, B: TSizeF): Boolean;
  begin
    { is there anything round at either end of the side? }
    Result := FIsRounded and ((FEdges[Side].Style in [kGrooveBorder, kRidgeBorder, kDoubleBorder]) or
      not A.IsZero or not B.IsZero);
  end;

begin
  Color := FEdges[Side].Color;
  { the color of the group, without what lets light through }
  Color.Alpha := Alpha;
  SideRect := ToRoundedRect(FOuter.Rect);
  case Side of
    kTopSide: IsCurved := Arcs(FInner.Radii.TopLeft, FInner.Radii.TopRight);
    kBottomSide: IsCurved := Arcs(FInner.Radii.BottomLeft, FInner.Radii.BottomRight);
    kLeftSide: IsCurved := Arcs(FInner.Radii.BottomLeft, FInner.Radii.TopLeft);
  else
    IsCurved := Arcs(FInner.Radii.BottomRight, FInner.Radii.TopRight);
  end;
  { a straight side needs only its own strip }
  if not IsCurved then
    SideRect := SideRectOf(SideRect, Side, FEdges[Side].Width);
  if Side in [kTopSide, kBottomSide] then
    PaintOneSide(SideRect, Side, kLeftSide, kRightSide, IsCurved, Color, Done)
  else
    PaintOneSide(SideRect, Side, kTopSide, kBottomSide, IsCurved, Color, Done);
end;

function HasUnmatchedColorsAtCorner(Style: TBorderStyle; Side, Adjacent: TBoxSide): Boolean;
begin
  Result := (Style in [kInsetBorder, kGrooveBorder, kRidgeBorder, kOutsetBorder]) and
    { at these corners a light side meets a dark one }
    (([Side, Adjacent] = [kTopSide, kRightSide]) or ([Side, Adjacent] = [kBottomSide, kLeftSide]));
end;

function TBorderPainter.ColorsMatchAtCorner(Side, Adjacent: TBoxSide): Boolean;
begin
  Result := FEdges[Adjacent].ShouldRender and (FEdges[Side].Color = FEdges[Adjacent].Color) and
    not HasUnmatchedColorsAtCorner(FEdges[Side].Style, Side, Adjacent);
end;

function StylesRequireMiter(Side, Adjacent: TBoxSide; Style, AdjacentStyle: TBorderStyle): Boolean;
begin
  { their lines have to end at an angle }
  Result := (Style = kDoubleBorder) or (AdjacentStyle in [kDoubleBorder, kGrooveBorder, kRidgeBorder]) or
    (Style <> AdjacentStyle) or HasUnmatchedColorsAtCorner(Style, Side, Adjacent);
end;

function TBorderPainter.ComputeMiter(Side, Adjacent: TBoxSide; Done: TBoxSides): TMiter;
begin
  { there is nothing at that end }
  if FEdges[Adjacent].UsedWidth = 0 then
    Exit(kNoMiter);
  { the other one will be drawn over it }
  if not (Adjacent in Done) and not (FEdges[Adjacent].Style in [kDottedBorder, kDashedBorder, kDoubleBorder]) then
    Exit(kNoMiter);
  { smooth edges, so that nothing shines through between two colors }
  if not ColorsMatchAtCorner(Side, Adjacent) then
    Exit(kSoftMiter);
  if StylesRequireMiter(Side, Adjacent, FEdges[Side].Style, FEdges[Adjacent].Style) then
    Result := kHardMiter
  else
    Result := kNoMiter;
end;

{ for corners that are rounder than the box is wide }
function AdjustedInnerBorder(const Inner: TFloatRoundedRect; Side: TBoxSide): TFloatRoundedRect;
const
  kSlack = 0.1;
var
  Overshoot, Largest: Single;
  None: TSizeF;
begin
  Result := Inner;
  None := TSizeF.Create(0, 0);
  case Side of
    kTopSide:
      begin
        { so much the corners need more than there is }
        Overshoot := Single(Result.Radii.TopLeft.Width + Result.Radii.TopRight.Width) - Result.Rect.Width;
        if Overshoot > kSlack then
        begin
          Result.Rect.Width := Result.Rect.Width + Overshoot;
          { it grows on the side without a corner }
          if Result.Radii.TopLeft.Width = 0 then
            Result.Rect.Offset(-Overshoot, 0);
        end;
        { corners of the other side do not matter here }
        Result.Radii.BottomLeft := None;
        Result.Radii.BottomRight := None;
        { high enough for the higher corner }
        Largest := Max(Result.Radii.TopLeft.Height, Result.Radii.TopRight.Height);
        if Largest > Result.Rect.Height then
          Result.Rect.Height := Largest;
      end;
    kBottomSide:
      begin
        Overshoot := Single(Result.Radii.BottomLeft.Width + Result.Radii.BottomRight.Width) - Result.Rect.Width;
        if Overshoot > kSlack then
        begin
          Result.Rect.Width := Result.Rect.Width + Overshoot;
          if Result.Radii.BottomLeft.Width = 0 then
            Result.Rect.Offset(-Overshoot, 0);
        end;
        Result.Radii.TopLeft := None;
        Result.Radii.TopRight := None;
        Largest := Max(Result.Radii.BottomLeft.Height, Result.Radii.BottomRight.Height);
        if Largest > Result.Rect.Height then
        begin
          Result.Rect.Offset(0, Result.Rect.Height - Largest);
          Result.Rect.Height := Largest;
        end;
      end;
    kLeftSide:
      begin
        Overshoot := Single(Result.Radii.TopLeft.Height + Result.Radii.BottomLeft.Height) - Result.Rect.Height;
        if Overshoot > kSlack then
        begin
          Result.Rect.Height := Result.Rect.Height + Overshoot;
          if Result.Radii.TopLeft.Height = 0 then
            Result.Rect.Offset(0, -Overshoot);
        end;
        Result.Radii.TopRight := None;
        Result.Radii.BottomRight := None;
        Largest := Max(Result.Radii.TopLeft.Width, Result.Radii.BottomLeft.Width);
        if Largest > Result.Rect.Width then
          Result.Rect.Width := Largest;
      end;
    kRightSide:
      begin
        Overshoot := Single(Result.Radii.TopRight.Height + Result.Radii.BottomRight.Height) - Result.Rect.Height;
        if Overshoot > kSlack then
        begin
          Result.Rect.Height := Result.Rect.Height + Overshoot;
          if Result.Radii.TopRight.Height = 0 then
            Result.Rect.Offset(0, -Overshoot);
        end;
        Result.Radii.TopLeft := None;
        Result.Radii.BottomLeft := None;
        Largest := Max(Result.Radii.TopRight.Width, Result.Radii.BottomRight.Width);
        if Largest > Result.Rect.Width then
        begin
          Result.Rect.Offset(Result.Rect.Width - Largest, 0);
          Result.Rect.Width := Largest;
        end;
      end;
  end;
end;

procedure TBorderPainter.PaintOneSide(const SideRect: TRect; Side, Adjacent1, Adjacent2: TBoxSide;
  IsCurved: Boolean; const Color: TColor; Done: TBoxSides);
var
  Miter1, Miter2: TMiter;
  ShouldClip: Boolean;
  Inner: TFloatRoundedRect;
  Width1, Width2: LongInt;
begin
  { this side has round corners, so all of it is cut out of the outer shape }
  if IsCurved then
  begin
    Miter1 := kSoftMiter;
    if ColorsMatchAtCorner(Side, Adjacent1) then
      Miter1 := kHardMiter;
    Miter2 := kSoftMiter;
    if ColorsMatchAtCorner(Side, Adjacent2) then
      Miter2 := kHardMiter;
    FContext.Save;
    ClipSidePolygon(Side, Miter1, Miter2);
    { corners that do not fit cannot be cut out in one go }
    if not FInner.IsRenderable then
    begin
      Inner := AdjustedInnerBorder(FInner, Side);
      if not Inner.IsEmpty then
        FContext.ClipOutRounded(Inner);
    end;
    { dashes must be wide enough for the sides at their ends too }
    DrawCurvedSide(FEdges[Side].Width, Max(Max(FEdges[Side].Width, FEdges[Adjacent1].Width),
      FEdges[Adjacent2].Width), Side, Color, FEdges[Side].Style);
    FContext.Restore;
    Exit;
  end;
  { straight sides are drawn with slanted ends, if that is enough }
  Miter1 := ComputeMiter(Side, Adjacent1, Done);
  Miter2 := ComputeMiter(Side, Adjacent2, Done);
  ShouldClip := (Miter1 = kHardMiter) or (Miter2 = kHardMiter) or
    (((Miter1 <> kNoMiter) or (Miter2 <> kNoMiter)) and (FEdges[Side].Style in [kDottedBorder, kDashedBorder]));
  { a hard edge can only be made with a clip }
  if ShouldClip then
  begin
    FContext.Save;
    ClipSidePolygon(Side, Miter1, Miter2);
    { the clip does it, so the line itself has straight ends }
    Miter1 := kNoMiter;
    Miter2 := kNoMiter;
  end;
  { how far the ends are slanted }
  Width1 := 0;
  if Miter1 <> kNoMiter then
    Width1 := FEdges[Adjacent1].Width;
  Width2 := 0;
  if Miter2 <> kNoMiter then
    Width2 := FEdges[Adjacent2].Width;
  DrawLineForBoxSide(FContext, SideRect.X, SideRect.Y, SideRect.Right, SideRect.Bottom, Side, Color,
    FEdges[Side].Style, Width1, Width2);
  if ShouldClip then
    FContext.Restore;
end;

procedure TBorderPainter.DrawCurvedSide(BorderThickness, StrokeThickness: LongInt; Side: TBoxSide;
  const Color: TColor; Style: TBorderStyle);
var
  Used: TColor;
begin
  if BorderThickness <= 0 then
    Exit;
  Used := Color;
  case Style of
    { these have ways of their own }
    kDottedBorder, kDashedBorder:
      begin
        DrawCurvedDashes(BorderThickness, StrokeThickness, Color, Style);
        Exit;
      end;
    kDoubleBorder:
      begin
        DrawCurvedDouble(Color);
        Exit;
      end;
    kRidgeBorder, kGrooveBorder:
      begin
        DrawCurvedRidgeOrGroove(Side, Color, Style);
        Exit;
      end;
    kInsetBorder, kOutsetBorder:
      Used := InsetOutsetColor(DarkenBoxSide(Side, Style), Color);
  end;
  { the clip leaves only what belongs to the border }
  FContext.FillRect(ToRoundedRect(FOuter.Rect), Used);
end;

procedure TBorderPainter.DrawCurvedDashes(BorderThickness, StrokeThickness: LongInt; const Color: TColor;
  Style: TBorderStyle);
const
  kMultiplier = 2 * 1.1;
var
  Center: TFloatRoundedRect;
  Builder: TSkPathBuilder;
  Path: TSkPath;
  Flags: TPaintFlags;
  Stroke: TStrokeStyle;
  Thickness: Single;
  Measure: TSkPathMeasure;
  Len: Single;
begin
  { a line through the middle of the border, all the way around }
  Center := SnappedRoundedBorderWithOutsets(FStyle, FBorderRect, CenterOutsets, FSides);
  Builder.AddRRect(Center.ToSkRRect, kSkPathCW, 0);
  Path := Builder.Detach;
  Stroke := kDottedStroke;
  if Style = kDashedBorder then
    Stroke := kDashedStroke;
  { dashes are drawn too wide, and a clip makes them end where the border does }
  if StrokeIsDashed(BorderThickness, Stroke) then
    Thickness := StrokeThickness * Single(kMultiplier)
  else
    Thickness := BorderThickness;
  { how long it is, for whole dashes }
  Len := 0;
  Measure.Init(Path, False);
  repeat
    Len := Len + Measure.Length;
  until not Measure.NextContour;
  Flags := MakeStrokeFlags(Color, Thickness);
  SetupStroke(Flags, Thickness, Stroke, Trunc(Len), BorderThickness, True);
  if not Path.IsEmpty then
    FContext.DrawPath(Path, Flags);
end;

procedure TBorderPainter.DrawCurvedDouble(const Color: TColor);
var
  R: TRect;
  Used: TPhysicalRect;
  Outsets, One: TPhysicalBoxStrut;
begin
  R := ToRoundedRect(FOuter.Rect);
  FContext.Save;
  { the inner line: all within the second third }
  FContext.ClipRounded(SnappedRoundedBorderWithOutsets(FStyle, FBorderRect, DoubleStripeOutsets(False), FSides));
  FContext.FillRect(R, Color);
  FContext.Restore;
  FContext.Save;
  Used := FBorderRect;
  Outsets := DoubleStripeOutsets(True);
  if BleedAvoidanceIsClipping(FBleed) then
  begin
    Used.Inflate(LayoutUnit(1));
    One := TPhysicalBoxStrut.Create(LayoutUnit(1), LayoutUnit(1), LayoutUnit(1), LayoutUnit(1));
    Outsets := Outsets - One;
  end;
  { the outer line: all outside of the first third }
  FContext.ClipOutRounded(SnappedRoundedBorderWithOutsets(FStyle, Used, Outsets, FSides));
  FContext.FillRect(R, Color);
  FContext.Restore;
end;

procedure TBorderPainter.DrawCurvedRidgeOrGroove(Side: TBoxSide; const Color: TColor; Style: TBorderStyle);
var
  IsDark: Boolean;
  R: TRect;
begin
  if Style = kGrooveBorder then
    IsDark := DarkenBoxSide(Side, kInsetBorder)
  else
    IsDark := DarkenBoxSide(Side, kOutsetBorder);
  R := ToRoundedRect(FOuter.Rect);
  { all in one color, and then the inner half in the other }
  FContext.FillRect(R, InsetOutsetColor(IsDark, Color));
  FContext.Save;
  FContext.ClipRounded(SnappedRoundedBorderWithOutsets(FStyle, FBorderRect, CenterOutsets, FSides));
  FContext.FillRect(R, InsetOutsetColor(not IsDark, Color));
  FContext.Restore;
end;

{ leaves only what belongs to the side: up to the lines from the outer corners to the inner ones. With curves the inner
  points are further on, so that no part of the curve is lost }
procedure TBorderPainter.ClipSidePolygon(Side: TBoxSide; First, Second: TMiter);
const
  kExtension = 1e-1;
type
  TQuad = array[0..3] of TPointF;
var
  Edge, Clipping, I, O: TQuad;
  Pentagon: array[0..4] of TPointF;
  HasPentagon: Boolean;
  Bound1, Bound2, Extension: TPointF;

  procedure UseEdges(O1, I1, I2, O2: LongInt);
  begin
    { outer corner, inner corner, inner corner, outer corner }
    Edge[0] := O[O1];
    Edge[1] := I[I1];
    Edge[2] := I[I2];
    Edge[3] := O[O2];
  end;

  procedure UsePentagon(X, Y: Single);
  begin
    { one more point, where both lines have crossed each other }
    HasPentagon := True;
    Pentagon[0] := Edge[0];
    Pentagon[1] := Edge[1];
    Pentagon[2] := TPointF.Create(X, Y);
    Pentagon[3] := Edge[2];
    Pentagon[4] := Edge[3];
  end;

  { moves the inner point on its line until it is behind the curve that starts X and Y away }
  procedure PastCurve(Outer, Inner: LongInt; X, Y: Single);
  var
    P: TPointF;
  begin
    P := Edge[Inner];
    FindIntersection(Edge[Outer], P, TPointF.Create(P.X + X, P.Y), TPointF.Create(P.X, P.Y + Y), Edge[Inner]);
  end;

  { but not past the inner side from A to B }
  procedure UpTo(Outer, Inner, A, B: LongInt);
  begin
    FindIntersection(Edge[Outer], Edge[Inner], I[A], I[B], Edge[Inner]);
  end;

  procedure SwapMiters;
  var
    Temp: TMiter;
  begin
    { on these sides the points go the other way around }
    Temp := First;
    First := Second;
    Second := Temp;
  end;

  procedure BoundsAtY(Y: Single);
  begin
    Bound1.Y := Y;
    Bound2.Y := Y;
  end;

  procedure BoundsAtX(X: Single);
  begin
    Bound1.X := X;
    Bound2.X := X;
  end;

var
  Radii: TCornerRadii;
begin
  HasPentagon := False;
  Radii := FInner.Radii;
  { corners from the upper left one, clockwise }
  I[0] := FInner.Rect.Origin;
  I[1] := TPointF.Create(FInner.Rect.Right, FInner.Rect.Y);
  I[2] := TPointF.Create(FInner.Rect.Right, FInner.Rect.Bottom);
  I[3] := TPointF.Create(FInner.Rect.X, FInner.Rect.Bottom);
  O[0] := FOuter.Rect.Origin;
  O[1] := TPointF.Create(FOuter.Rect.Right, FOuter.Rect.Y);
  O[2] := TPointF.Create(FOuter.Rect.Right, FOuter.Rect.Bottom);
  O[3] := TPointF.Create(FOuter.Rect.X, FOuter.Rect.Bottom);
  { the same for each side, turned by a quarter each time }
  case Side of
    kTopSide:
      begin
        UseEdges(0, 0, 1, 1);
        Bound1 := TPointF.Create(Edge[0].X, Edge[1].Y);
        Bound2 := TPointF.Create(Edge[3].X, Edge[2].Y);
        Extension := TPointF.Create(-Single(kExtension), 0);
        { there is a curve at the first corner }
        if not Radii.TopLeft.IsZero then
        begin
          PastCurve(0, 1, Radii.TopLeft.Width, Radii.TopLeft.Height);
          BoundsAtY(Edge[1].Y);
          { it must not go out at the other side of the box }
          if Edge[1].Y > I[2].Y then
            UpTo(0, 1, 3, 2);
          if Edge[1].X > I[2].X then
            UpTo(0, 1, 1, 2);
          if (Edge[2].Y < Edge[1].Y) and (Edge[2].X > Edge[1].X) then
            UsePentagon(Edge[2].X, Edge[1].Y);
        end;
        { and a curve at the second one }
        if not Radii.TopRight.IsZero then
        begin
          PastCurve(3, 2, -Radii.TopRight.Width, Radii.TopRight.Height);
          if Bound1.Y < Edge[2].Y then
            BoundsAtY(Edge[2].Y);
          if Edge[2].Y > I[3].Y then
            UpTo(3, 2, 3, 2);
          if Edge[2].X < I[3].X then
            UpTo(3, 2, 0, 3);
          if (Edge[2].Y > Edge[1].Y) and (Edge[2].X > Edge[1].X) then
            UsePentagon(Edge[1].X, Edge[2].Y);
        end;
      end;
    kLeftSide:
      begin
        SwapMiters;
        UseEdges(3, 3, 0, 0);
        Bound1 := TPointF.Create(Edge[1].X, Edge[0].Y);
        Bound2 := TPointF.Create(Edge[2].X, Edge[3].Y);
        Extension := TPointF.Create(0, Single(kExtension));
        if not Radii.TopLeft.IsZero then
        begin
          PastCurve(3, 2, Radii.TopLeft.Width, Radii.TopLeft.Height);
          BoundsAtX(Edge[2].X);
          if Edge[2].Y > I[2].Y then
            UpTo(3, 2, 3, 2);
          if Edge[2].X > I[2].X then
            UpTo(3, 2, 1, 2);
          if (Edge[2].Y < Edge[1].Y) and (Edge[2].X > Edge[1].X) then
            UsePentagon(Edge[2].X, Edge[1].Y);
        end;
        if not Radii.BottomLeft.IsZero then
        begin
          PastCurve(0, 1, Radii.BottomLeft.Width, -Radii.BottomLeft.Height);
          if Bound1.X < Edge[1].X then
            BoundsAtX(Edge[1].X);
          if Edge[1].Y < I[1].Y then
            UpTo(0, 1, 0, 1);
          if Edge[1].X > I[1].X then
            UpTo(0, 1, 1, 2);
          if (Edge[2].Y < Edge[1].Y) and (Edge[2].X < Edge[1].X) then
            UsePentagon(Edge[1].X, Edge[2].Y);
        end;
      end;
    kBottomSide:
      begin
        SwapMiters;
        UseEdges(2, 2, 3, 3);
        Bound1 := TPointF.Create(Edge[0].X, Edge[1].Y);
        Bound2 := TPointF.Create(Edge[3].X, Edge[2].Y);
        Extension := TPointF.Create(Single(kExtension), 0);
        if not Radii.BottomLeft.IsZero then
        begin
          PastCurve(3, 2, Radii.BottomLeft.Width, -Radii.BottomLeft.Height);
          BoundsAtY(Edge[2].Y);
          if Edge[2].Y < I[1].Y then
            UpTo(3, 2, 0, 1);
          if Edge[2].X > I[1].X then
            UpTo(3, 2, 1, 2);
          if (Edge[2].Y < Edge[1].Y) and (Edge[2].X < Edge[1].X) then
            UsePentagon(Edge[1].X, Edge[2].Y);
        end;
        if not Radii.BottomRight.IsZero then
        begin
          PastCurve(0, 1, -Radii.BottomRight.Width, -Radii.BottomRight.Height);
          if Bound1.Y > Edge[1].Y then
            BoundsAtY(Edge[1].Y);
          if Edge[1].Y < I[0].Y then
            UpTo(0, 1, 0, 1);
          if Edge[1].X < I[0].X then
            UpTo(0, 1, 0, 3);
          if (Edge[2].X < Edge[1].X) and (Edge[2].Y > Edge[1].Y) then
            UsePentagon(Edge[2].X, Edge[1].Y);
        end;
      end;
    kRightSide:
      begin
        UseEdges(1, 1, 2, 2);
        Bound1 := TPointF.Create(Edge[1].X, Edge[0].Y);
        Bound2 := TPointF.Create(Edge[2].X, Edge[3].Y);
        Extension := TPointF.Create(0, -Single(kExtension));
        if not Radii.TopRight.IsZero then
        begin
          PastCurve(0, 1, -Radii.TopRight.Width, Radii.TopRight.Height);
          BoundsAtX(Edge[1].X);
          if Edge[1].Y > I[3].Y then
            UpTo(0, 1, 3, 2);
          if Edge[1].X < I[3].X then
            UpTo(0, 1, 0, 3);
          if (Edge[2].Y > Edge[1].Y) and (Edge[2].X > Edge[1].X) then
            UsePentagon(Edge[1].X, Edge[2].Y);
        end;
        if not Radii.BottomRight.IsZero then
        begin
          PastCurve(3, 2, -Radii.BottomRight.Width, -Radii.BottomRight.Height);
          if Bound1.X > Edge[2].X then
            BoundsAtX(Edge[2].X);
          if Edge[2].Y < I[0].Y then
            UpTo(3, 2, 0, 1);
          if Edge[2].X < I[0].X then
            UpTo(3, 2, 0, 3);
          if (Edge[2].X < Edge[1].X) and (Edge[2].Y > Edge[1].Y) then
            UsePentagon(Edge[2].X, Edge[1].Y);
        end;
      end;
  end;
  { both ends are the same, so one clip is enough }
  if First = Second then
  begin
    { the lines have crossed, and corners do not fit }
    if HasPentagon and not FInner.IsRenderable then
      ClipPolygon(FContext, Pentagon, First = kSoftMiter)
    else
      ClipPolygon(FContext, Edge, First = kSoftMiter);
    Exit;
  end;
  { one corner with smooth edges, the other without. The clip for each ends where the other one starts }
  if First <> kNoMiter then
  begin
    Clipping[0] := Edge[0] + Extension;
    Clipping[1] := TPointF.Create(0, 0);
    FindIntersection(Edge[0], Edge[1], Bound1, Bound2, Clipping[1]);
    Clipping[1] := Clipping[1] + Extension;
    Clipping[2] := Bound2;
    Clipping[3] := Edge[3];
    ClipPolygon(FContext, Clipping, First = kSoftMiter);
  end;
  if Second <> kNoMiter then
  begin
    Clipping[0] := Edge[0];
    Clipping[1] := Bound1;
    Clipping[2] := TPointF.Create(0, 0);
    FindIntersection(Edge[2], Edge[3], Bound1, Bound2, Clipping[2]);
    Clipping[2] := Clipping[2] - Extension;
    Clipping[3] := Edge[3] - Extension;
    ClipPolygon(FContext, Clipping, Second = kSoftMiter);
  end;
end;

{ ---- for others ------------------------------------------------------------------------ }

procedure PaintBoxBorder(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Bleed: TBleedAvoidance; Sides: TBoxSides);
var
  Painter: TBorderPainter;
begin
  Painter := TBorderPainter.Create(Context, BorderRect, Style, Bleed, Sides);
  try
    Painter.Paint;
  finally
    Painter.Free;
  end;
end;

procedure PaintBorderArea(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Bleed: TBleedAvoidance; Sides: TBoxSides);
var
  Painter: TBorderPainter;
begin
  Painter := TBorderPainter.Create(Context, BorderRect, Style, Bleed, Sides);
  try
    Painter.MakeBlack;
    Painter.Paint;
  finally
    Painter.Free;
  end;
end;

procedure PaintBoxOutline(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Width: LongInt; const InnerOutsets: TPhysicalBoxStrut);
var
  Painter: TBorderPainter;
begin
  Painter := TBorderPainter.CreateOutline(Context, BorderRect, Style, Width, InnerOutsets);
  try
    Painter.Paint;
  finally
    Painter.Free;
  end;
end;

end.
