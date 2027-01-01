{ ui.native_theme - how buttons, fields and other controls look. After Chromium 150's ui/native_theme/native_theme.cc,
  native_theme_base.cc and native_theme_aura.cc, with the colours of ui/color/color_provider_utils.cc. Copyright 2010
  and 2022 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here:
  - there is one look, that of Linux, and no class for others to change it;
  - nothing is pointed at or pressed yet, and no field was filled in by the browser;
  - no scrollbars, menus or windows, and no colours for more contrast. }
unit ui.native_theme;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses
  gfx.geometry, skia.color, cc.paint_op_buffer;

type
  { the parts of controls that are drawn here }
  TNativeThemePart = (kCheckboxPart, kRadioPart, kPushButtonPart, kTextFieldPart, kProgressBarPart, kSliderTrackPart,
    kSliderThumbPart);

  { for all controls }
  TControlLook = record
    IsDisabled, IsDark: Boolean;
    { the page wants this one for what is chosen or filled }
    HasAccent: Boolean;
    Accent: TSkColor;
    { how many times larger than normal the page is }
    Zoom: Single;
  end;

  TArrowDirection = (kArrowDown, kArrowLeft, kArrowRight);

  TMenuListArrow = record
    Direction: TArrowDirection;
    { the left end of the arrow and the middle of its height, or for one to the side the other way round }
    X, Y, Size: LongInt;
    Color: TSkColor;
  end;

  TSliderLook = record
    IsVertical, IsRightToLeft: Boolean;
    { where the thumb is in the slider }
    ThumbX, ThumbY: LongInt;
  end;

const
  { of the arrows at the ends of scrollbars, and of those in controls }
  kArrowButtonWidth = 15;

{ each draws one control, or a part of one, into Rect }
procedure PaintCheckbox(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  IsChecked, IsIndeterminate: Boolean);
procedure PaintRadio(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook; IsChecked: Boolean);
procedure PaintButton(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook);
procedure PaintTextField(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  HasBackground, HasBorder: Boolean);
procedure PaintMenuListArrow(Context: TPaintRecorder; const Rect: TRect; const Arrow: TMenuListArrow);
procedure PaintSliderTrack(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  const Slider: TSliderLook);
procedure PaintSliderThumb(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook);
{ Value: the part that is done. If nobody knows how much that is, it is a piece that moves }
procedure PaintProgressBar(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  Value: TRect; IsDeterminate, IsHorizontal: Boolean);
{ up and down, or left and right }
procedure PaintInnerSpinButton(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  IsHorizontal: Boolean);

{ what the colour that the page wants must be told apart from }
function AccentBackground(Part: TNativeThemePart; IsDisabled, IsDark: Boolean): TSkColor;

function BorderRadiusOf(Part: TNativeThemePart; Width, Height: Single): Single;
{ a line is never thinner than a pixel }
function AdjustBorderWidthByZoom(Width, Zoom: Single): Single;
function AdjustBorderRadiusByZoom(Part: TNativeThemePart; Radius, Zoom: Single): Single;

implementation

uses
  Math, skia.geometry, skia.paint, skia.path, skia.rect, skia.rrect, blink.float_rounded_rect;

type
  { what the colours are for }
  TControlColor = (kBorder, kAccentFill, kCheckboxBackground, kFill, kLightenLayer, kSlider, kSliderBorder,
    kArrowBackground, kArrow, kButtonBorder, kButtonFill);

const
  { [is it dark][is it disabled] }
  kColors: array[Boolean, Boolean, TControlColor] of TSkColor = (
    (($FF767676, $FF0075FF, $FFFFFFFF, $FFEFEFEF, $33A9A9A9, $FF0075FF, $80767676, $FFF1F1F1, $FF505050, $FF767676,
      $FFEFEFEF),
    ($4D767676, $4D767676, $99FFFFFF, $4DEFEFEF, $33A9A9A9, $FFCBCBCB, $4D767676, $FFF1F1F1, $4D505050, $4D767676,
      $4DEFEFEF)),
    (($FF858585, $FF99C8FF, $FF3B3B3B, $FF3B3B3B, $FF3B3B3B, $FF99C8FF, $FF858585, $FF424242, $FFFFFFFF, $FF6B6B6B,
      $FF6B6B6B),
    ($FF626262, $FF757575, $FF3B3B3B, $FF363636, $FF3B3B3B, $FF757575, $FF626262, $FF363636, $FFAFAFAF, $FF363636,
      $FF363636)));

  { how large they are when nothing is zoomed }
  kCheckboxSize = 13;
  kSliderTrackThickness = 8;
  kSliderThumbThickness = 16;
  kBorderWidth: Single = 1;

function ColorOf(const Look: TControlLook; Color: TControlColor): TSkColor4f;
begin
  Result := TSkColor4f.FromSkColor(kColors[Look.IsDark, Look.IsDisabled, Color]);
end;

{ the colour the page wants, unless there is none, or the control cannot be used }
function AccentOr(const Look: TControlLook; Color: TControlColor): TSkColor4f;
begin
  if Look.HasAccent and not Look.IsDisabled then
    Result := TSkColor4f.FromSkColor(Look.Accent)
  else
    Result := ColorOf(Look, Color);
end;

function AccentBackground(Part: TNativeThemePart; IsDisabled, IsDark: Boolean): TSkColor;
begin
  { behind the check mark; for the others it is the empty part of the bar }
  if Part in [kCheckboxPart, kRadioPart] then
    Result := kColors[IsDark, IsDisabled, kCheckboxBackground]
  else
    Result := kColors[IsDark, False, kFill];
end;

function BorderRadiusOf(Part: TNativeThemePart; Width, Height: Single): Single;
begin
  case Part of
    kCheckboxPart, kPushButtonPart, kTextFieldPart: Result := 2;
    { more than half of any bar: so the ends are round }
    kProgressBarPart, kSliderTrackPart: Result := 40;
  else
    { half of the larger side: a circle }
    Result := Max(Width, Height) * Single(0.5);
  end;
end;

function AdjustBorderWidthByZoom(Width, Zoom: Single): Single;
begin
  Result := Max(Floor(Width * Zoom), 1);
end;

function AdjustBorderRadiusByZoom(Part: TNativeThemePart; Radius, Zoom: Single): Single;
begin
  Result := Radius;
  { the others are round, and stay so at any size }
  if Part in [kCheckboxPart, kTextFieldPart, kPushButtonPart] then
    Result := AdjustBorderWidthByZoom(Radius, Zoom);
end;

{ with the same radius at each corner }
procedure DrawRoundRect(Context: TPaintRecorder; const R: TSkRect; Radius: Single; const Flags: TPaintFlags);
begin
  Context.DrawRRect(TSkRRect.MakeRectXY(R, Radius, Radius), Flags);
end;

procedure MakeStroke(var Flags: TPaintFlags; Width: Single);
begin
  Flags.Paint.Style := kSkStroke;
  Flags.Paint.StrokeWidth := Width;
end;

{ what cannot be used is drawn see-through. This goes under it, so that the page behind is not too strong }
procedure PaintLightenLayer(Context: TPaintRecorder; const R: TSkRect; Radius: Single; const Look: TControlLook);
begin
  if Look.IsDisabled then
    DrawRoundRect(Context, R, Radius, TPaintFlags.Make(ColorOf(Look, kLightenLayer), True));
end;

{ nothing is drawn outside of the place for it }
procedure BeginPart(Context: TPaintRecorder; const Rect: TRect);
begin
  { the caller gives it back with Restore }
  Context.Save;
  Context.ClipRect(ToSkRect(Rect));
end;

{ --- check boxes and radio buttons }

{ the square in the middle of Rect. False if it is too small for more than a dot }
function PaintCheckboxOrRadio(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  IsChecked, HasBorder: Boolean; Radius: Single; out Square: TSkRect): Boolean;
var
  Side: Single;
  Border: TSkColor4f;
  Background: TSkRect;
  Flags: TPaintFlags;
begin
  { as large as fits }
  Side := Min(Rect.Width, Rect.Height);
  Square := TSkRect.MakeXYWH(Rect.X + (Rect.Width - Side) / 2, Rect.Y + (Rect.Height - Side) / 2, Side, Side);
  if IsChecked then
    Border := AccentOr(Look, kAccentFill)
  else
    Border := ColorOf(Look, kBorder);
  { too small for a border: one colour is all that can be seen }
  if Square.Width <= 2 then
  begin
    Context.DrawRect(Square, TPaintFlags.Make(Border));
    Exit(False);
  end;
  { it must not be seen outside of the border }
  Background := Square.MakeInset(kBorderWidth * Single(0.2), kBorderWidth * Single(0.2));
  PaintLightenLayer(Context, Background, Radius, Look);
  DrawRoundRect(Context, Background, Radius, TPaintFlags.Make(ColorOf(Look, kCheckboxBackground), True));
  if HasBorder then
  begin
    Flags := TPaintFlags.Make(Border, True);
    MakeStroke(Flags, kBorderWidth);
    { a line is drawn to both sides of its path, so the path is half of its width inside }
    DrawRoundRect(Context, Square.MakeInset(kBorderWidth / 2, kBorderWidth / 2), Radius, Flags);
  end;
  Result := not Square.IsEmpty;
end;

procedure PaintCheckbox(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  IsChecked, IsIndeterminate: Boolean);
{ when some, but not all, of what it stands for is chosen }
const
  kDashWidth = 8;
  kDashHeight = 2;
var
  Radius: Single;
  Square: TSkRect;
  Flags: TPaintFlags;
  Check: TSkPathBuilder;
  P: TSkPoint;
begin
  BeginPart(Context, Rect);
  Radius := BorderRadiusOf(kCheckboxPart, Rect.Width, Rect.Height);
  { nothing more to draw: it is too small, or not checked }
  if not PaintCheckboxOrRadio(Context, Rect, Look, IsChecked, not IsChecked and not IsIndeterminate, Radius, Square)
    or not IsChecked and not IsIndeterminate then
  begin
    Context.Restore;
    Exit;
  end;
  { chosen: the whole square is filled, and the mark is drawn on it in the colour of the background }
  DrawRoundRect(Context, Square, Radius, TPaintFlags.Make(AccentOr(Look, kAccentFill), True));
  Flags := TPaintFlags.Make(ColorOf(Look, kCheckboxBackground), True);
  if IsIndeterminate then
    { the dash in the middle, as large a part of the square as in one of 13 pixels }
    DrawRoundRect(Context, Square.MakeInset(
      Single((kCheckboxSize - kDashWidth) / 2) * Square.Width / kCheckboxSize,
      Single((kCheckboxSize - kDashHeight) / 2) * Square.Height / kCheckboxSize), Radius, Flags)
  else
  begin
    { the mark: from the left, a bit down to the right, and up to the corner }
    P := TSkPoint.Make(Square.Left + Square.Width * Single(0.2), Square.CenterY);
    Check.MoveTo(P);
    Check.LineTo(P.X + Square.Width * Single(0.2), P.Y + Square.Height * Single(0.2));
    Check.LineTo(Square.Right - Square.Width * Single(0.2), Square.Top + Square.Height * Single(0.2));
    MakeStroke(Flags, Square.Height * Single(0.16));
    Context.DrawPath(Check.Detach, Flags);
  end;
  Context.Restore;
end;

procedure PaintRadio(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook; IsChecked: Boolean);
var
  Radius: Single;
  Square: TSkRect;
begin
  BeginPart(Context, Rect);
  Radius := BorderRadiusOf(kRadioPart, Rect.Width, Rect.Height);
  { the dot, with a fifth of the square around it on each side }
  if PaintCheckboxOrRadio(Context, Rect, Look, IsChecked, True, Radius, Square) and IsChecked then
    DrawRoundRect(Context, Square.MakeInset(Double(Square.Width) * 0.2, Double(Square.Height) * 0.2), Radius,
      TPaintFlags.Make(AccentOr(Look, kAccentFill), True));
  Context.Restore;
end;

{ --- buttons and fields }

procedure PaintButton(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook);
var
  R: TSkRect;
  Width, Radius: Single;
  Flags: TPaintFlags;
begin
  BeginPart(Context, Rect);
  R := ToSkRect(Rect);
  Flags := TPaintFlags.Make(ColorOf(Look, kButtonFill), True);
  { too small for a border and round corners }
  if (Rect.Width < 5) or (Rect.Height < 5) then
  begin
    Context.DrawRect(R, Flags);
    Context.Restore;
    Exit;
  end;
  Width := AdjustBorderWidthByZoom(kBorderWidth, Look.Zoom);
  { the line has its middle in the path: half of the width inside, and all of it can be seen }
  R.Inset(Width / 2, Width / 2);
  Radius := AdjustBorderRadiusByZoom(kPushButtonPart, BorderRadiusOf(kPushButtonPart, R.Width, R.Height), Look.Zoom);
  PaintLightenLayer(Context, R, Radius, Look);
  DrawRoundRect(Context, R, Radius, Flags);
  Flags := TPaintFlags.Make(ColorOf(Look, kButtonBorder), True);
  MakeStroke(Flags, Width);
  DrawRoundRect(Context, R, Radius, Flags);
  Context.Restore;
end;

procedure PaintTextField(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  HasBackground, HasBorder: Boolean);
var
  R: TSkRect;
  Width, Radius: Single;
  Flags: TPaintFlags;
begin
  BeginPart(Context, Rect);
  R := ToSkRect(Rect);
  Width := AdjustBorderWidthByZoom(kBorderWidth, Look.Zoom);
  R.Inset(Width / 2, Width / 2);
  Radius := AdjustBorderRadiusByZoom(kTextFieldPart, BorderRadiusOf(kTextFieldPart, R.Width, R.Height), Look.Zoom);
  { a page with a background or a border of its own does without these }
  if HasBackground then
  begin
    PaintLightenLayer(Context, R, Radius, Look);
    DrawRoundRect(Context, R, Radius, TPaintFlags.Make(ColorOf(Look, kCheckboxBackground)));
  end;
  if HasBorder then
  begin
    Flags := TPaintFlags.Make(ColorOf(Look, kBorder));
    MakeStroke(Flags, Width);
    DrawRoundRect(Context, R, Radius, Flags);
  end;
  Context.Restore;
end;

{ --- arrows }

procedure PaintMenuListArrow(Context: TPaintRecorder; const Rect: TRect; const Arrow: TMenuListArrow);
{ half as high as it is wide, or the other way round }
var
  IsDown: Boolean;
  Width, Height, TooHigh, TooWide: LongInt;
  R: TRect;
  Path: TSkPathBuilder;
  Flags: TPaintFlags;
begin
  BeginPart(Context, Rect);
  IsDown := Arrow.Direction = kArrowDown;
  if IsDown then
  begin
    Width := Arrow.Size;
    Height := Width div 2;
    R := TRect.Create(Arrow.X, Arrow.Y - Height div 2, Width, Height);
  end
  else
  begin
    Height := Arrow.Size;
    Width := Height div 2;
    R := TRect.Create(Arrow.X - Width div 2, Arrow.Y, Width, Height);
  end;
  { no part of it outside of the control }
  R.Intersect(Rect);
  if (R.Width <> Width) or (R.Height <> Height) then
  begin
    { it does not fit: smaller, but with the same shape, and in the middle of its place }
    TooHigh := Height - R.Height;
    TooWide := Width - R.Width;
    if IsDown then
    begin
      { what is missing more decides about the size }
      if TooHigh * 2 > TooWide then
        R.Width := R.Height * 2
      else
        R.Height := R.Width div 2;
      R.Origin := TPoint.Create(Arrow.X + (Width - R.Width) div 2, Arrow.Y - R.Height div 2);
    end
    else
    begin
      if TooHigh > TooWide * 2 then
        R.Width := R.Height div 2
      else
        R.Height := R.Width * 2;
      R.Origin := TPoint.Create(Arrow.X - R.Width div 2, Arrow.Y + (Height - R.Height) div 2);
    end;
  end;
  { three points, and two lines between them: an open angle }
  case Arrow.Direction of
    kArrowDown:
      begin
        Path.MoveTo(R.X, R.Y);
        Path.LineTo(R.X + R.Width div 2, R.Bottom);
        Path.LineTo(R.Right, R.Y);
      end;
    kArrowLeft:
      begin
        Path.MoveTo(R.Right, R.Y);
        Path.LineTo(R.X, R.Y + R.Height div 2);
        Path.LineTo(R.Right, R.Bottom);
      end;
    kArrowRight:
      begin
        Path.MoveTo(R.X, R.Y);
        Path.LineTo(R.Right, R.Y + R.Height div 2);
        Path.LineTo(R.X, R.Bottom);
      end;
  end;
  Flags := TPaintFlags.Make(TSkColor4f.FromSkColor(Arrow.Color), True);
  MakeStroke(Flags, 2);
  Context.DrawPath(Path.Detach, Flags);
  Context.Restore;
end;

{ IsFlipped: the arrow points down or left }
procedure PaintArrowButton(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  IsVertical, IsFlipped: Boolean);
var
  Shorter, Longer, Side, Length: LongInt;
  R: TRect;
  P: array[0..2] of TSkPoint;
  Path: TSkPathBuilder;
  Double_: Single;
  I: LongInt;
begin
  Context.DrawRect(ToSkRect(Rect), TPaintFlags.Make(ColorOf(Look, kArrowBackground)));
  { the arrow is made for a square in the middle of the button }
  Shorter := Min(Rect.Width, Rect.Height);
  Longer := Max(Rect.Width, Rect.Height);
  { a quarter of the longer side stays free at each end }
  Side := Min(Shorter, Longer - (Longer + 3) div 4 * 2);
  R := TRect.Create(Rect.X + (Rect.Width - Side + 1) div 2, Rect.Y + (Rect.Height - Side + 1) div 2, Side, Side);
  { from the base of the triangle to its point }
  Length := Side div 2 + 1;
  { the triangle that points up, then the one that points right }
  if IsVertical then
  begin
    P[0] := TSkPoint.Make(R.X, R.Bottom - Length div 2 + 1);
    P[1] := TSkPoint.Make(P[0].X + Side, P[0].Y);
    P[2] := TSkPoint.Make(P[1].X - Single(Side) / 2, P[1].Y - Length);
  end
  else
  begin
    P[0] := TSkPoint.Make(R.X + Length div 2, R.Y);
    P[1] := TSkPoint.Make(P[0].X, P[0].Y + Side);
    P[2] := TSkPoint.Make(P[1].X + Length, P[1].Y - Single(Side) / 2);
  end;
  { mirrored at the middle of the square }
  if IsFlipped then
    for I := 0 to 2 do
      if IsVertical then
      begin
        { in one step, and as a Single: as in the original, so that the rounding is the same }
        Double_ := 2 * R.Y + Side;
        P[I].Y := Double_ - P[I].Y;
      end
      else
      begin
        Double_ := 2 * R.X + Side;
        P[I].X := Double_ - P[I].X;
      end;
  Path.AddPolygon(@P[0], 3, True);
  Context.DrawPath(Path.Detach, TPaintFlags.Make(ColorOf(Look, kArrow)));
end;

procedure PaintInnerSpinButton(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  IsHorizontal: Boolean);
var
  R: TRect;
begin
  BeginPart(Context, Rect);
  R := Rect;
  { beside each other or one above the other, each half of the whole }
  if IsHorizontal then
  begin
    R.Height := R.Height div 2;
    PaintArrowButton(Context, R, Look, True, False);
    R.Y := R.Bottom;
    PaintArrowButton(Context, R, Look, True, True);
  end
  else
  begin
    R.Width := R.Width div 2;
    PaintArrowButton(Context, R, Look, False, True);
    R.X := R.Right;
    PaintArrowButton(Context, R, Look, False, False);
  end;
  Context.Restore;
end;

{ --- sliders and progress bars }

{ the bar in the middle of Rect. IsValue: only up to the thumb }
function AlignSliderTrack(const Rect: TRect; const Slider: TSliderLook; IsValue: Boolean; Thickness: Single): TSkRect;
var
  Half, Center: Single;
begin
  Result := ToSkRect(Rect);
  Half := Thickness / 2;
  if Slider.IsVertical then
  begin
    if IsValue then
      { from the right to the left, or from the bottom to the top: the value begins at the other end }
      if Slider.IsRightToLeft then
        Result.Top := Result.Top + Slider.ThumbY + Half
      else
        Result.Bottom := Result.Top + Slider.ThumbY + Half;
    Center := Rect.X + Single(Rect.Width) / 2;
    { not outside of Rect, when the bar is thicker than that }
    Result.Left := Max(Result.Left, Center - Half);
    Result.Right := Min(Result.Right, Center + Half);
  end
  else
  begin
    if IsValue then
      if Slider.IsRightToLeft then
        Result.Left := Result.Left + Slider.ThumbX + Half
      else
        Result.Right := Result.Left + Slider.ThumbX + Half;
    Center := Rect.Y + Single(Rect.Height) / 2;
    Result.Top := Max(Result.Top, Center - Half);
    Result.Bottom := Min(Result.Bottom, Center + Half);
  end;
end;

procedure PaintBarBorder(Context: TPaintRecorder; const Bar: TSkRect; Radius: Single; const Look: TControlLook);
var
  Width: Single;
  Flags: TPaintFlags;
begin
  Width := AdjustBorderWidthByZoom(kBorderWidth, Look.Zoom);
  Flags := TPaintFlags.Make(ColorOf(Look, kSliderBorder), True);
  MakeStroke(Flags, Width);
  DrawRoundRect(Context, Bar.MakeInset(Width / 2, Width / 2), Radius, Flags);
end;

procedure PaintSliderTrack(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  const Slider: TSliderLook);
var
  Thickness, Radius: Single;
  Bar: TSkRect;
begin
  BeginPart(Context, Rect);
  { the thickness grows with the zoom, and the length is what the page gives it }
  Thickness := kSliderTrackThickness * Look.Zoom;
  Bar := AlignSliderTrack(Rect, Slider, False, Thickness);
  Radius := BorderRadiusOf(kSliderTrackPart, Bar.Width, Bar.Height);
  { the thumb covers the ends }
  if Slider.IsVertical then
    Bar.Inset(0, 1)
  else
    Bar.Inset(1, 0);
  { first the whole bar, then the part up to the thumb, cut out of the same shape in another colour }
  DrawRoundRect(Context, Bar, Radius, TPaintFlags.Make(ColorOf(Look, kFill), True));
  Context.Save;
  Context.ClipRect(AlignSliderTrack(Rect, Slider, True, Thickness), True);
  DrawRoundRect(Context, Bar, Radius, TPaintFlags.Make(AccentOr(Look, kSlider), True));
  Context.Restore;
  PaintBarBorder(Context, Bar, Radius, Look);
  Context.Restore;
end;

procedure PaintSliderThumb(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook);
var
  R: TSkRect;
begin
  BeginPart(Context, Rect);
  R := ToSkRect(Rect);
  { half a pixel less, as the edge is drawn softly }
  DrawRoundRect(Context, R.MakeInset(0.5, 0.5), BorderRadiusOf(kSliderThumbPart, R.Width, R.Height),
    TPaintFlags.Make(AccentOr(Look, kSlider), True));
  Context.Restore;
end;

procedure PaintProgressBar(Context: TPaintRecorder; const Rect: TRect; const Look: TControlLook;
  Value: TRect; IsDeterminate, IsHorizontal: Boolean);
var
  Slider: TSliderLook;
  Thickness, Radius: Single;
  Bar, Done: TSkRect;
  Flags: TPaintFlags;
begin
  BeginPart(Context, Rect);
  Slider := Default(TSliderLook);
  Slider.IsVertical := not IsHorizontal;
  if IsHorizontal then
    Thickness := Rect.Height
  else
    Thickness := Rect.Width;
  { half as thick as its place is, like a slider's }
  Thickness := Thickness * kSliderTrackThickness / kSliderThumbThickness;
  Bar := AlignSliderTrack(Rect, Slider, False, Thickness);
  Radius := BorderRadiusOf(kProgressBarPart, Bar.Width, Bar.Height);
  DrawRoundRect(Context, Bar, Radius, TPaintFlags.Make(ColorOf(Look, kFill), True));
  { so that one sees it at all }
  if IsHorizontal and (Value.Width > 0) then
    Value.Width := Max(Value.Width, 2)
  else if not IsHorizontal and (Value.Height > 0) then
    Value.Height := Max(Value.Height, 2);
  Done := AlignSliderTrack(Value, Slider, False, Thickness);
  Flags := TPaintFlags.Make(AccentOr(Look, kAccentFill), True);
  if IsDeterminate then
  begin
    { the part that is done ends with a straight edge, inside of the round bar }
    Context.ClipRRect(TSkRRect.MakeRectXY(Bar, Radius, Radius), True);
    Context.DrawRect(Done, Flags);
  end
  else
    { the piece that moves has round ends of its own }
    DrawRoundRect(Context, Done, Radius, Flags);
  PaintBarBorder(Context, Bar, Radius, Look);
  Context.Restore;
end;

end.
