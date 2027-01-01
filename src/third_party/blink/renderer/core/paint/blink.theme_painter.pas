{ blink.theme_painter - controls with the look of the system instead of the background and border of their boxes. After
  Chromium 150's core/paint/theme_painter.cc, theme_painter_default.cc, scrollable_area_painter.cc and parts of
  paint_layer_scrollable_area.cc, core/layout/layout_progress.cc and layout_theme_default.cc.
  Copyright (C) 2006, 2007 Apple Inc., 2007-2009, 2012 Google Inc. and The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt and
  LICENSE.
  What is different here:
  - nobody points at a control or presses it yet, so the cross that empties a search field is never shown;
  - a progress bar without a value stands still. }
unit blink.theme_painter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.computed_style, blink.layout_geometry, blink.layout_result, cc.paint_op_buffer;

function HasAppearance(Style: TComputedStyle): Boolean;
{ False if the box gets its background too, and then what PaintDecorations draws }
function PaintTheme(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect): Boolean;
procedure PaintThemeDecorations(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
{ does a control without its look have no border either? }
function ThemeReplacesBorder(Style: TComputedStyle): Boolean;

{ the corner by which one makes a box larger }
function IsResizerOnLeft(Style: TComputedStyle): Boolean;
function ResizerCorner(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset): TRect;
procedure PaintResizer(Context: TPaintRecorder; const Corner: TRect; IsOnLeft: Boolean);

implementation

uses
  Math, gfx.color_utils, skia.color, skia.paint, skia.path, ui.native_theme, blink.atomic_string,
  blink.box_border_painter, blink.color, blink.css_value, blink.css_value_keywords, blink.dom, blink.form_state,
  blink.graphics_context, blink.layout_style, blink.layout_unit, blink.qualified_name, blink.shadow_elements,
  blink.style_color, blink.writing_mode;

type
  Kw = TCSSValueID;

function HasAppearance(Style: TComputedStyle): Boolean;
begin
  Result := Style.EffectiveAppearance <> TAppearance.kNoAppearance;
end;

{ the others keep the border of their style }
function ThemeReplacesBorder(Style: TComputedStyle): Boolean;
begin
  Result := not (Style.EffectiveAppearance in [TAppearance.kNoAppearance, TAppearance.kBaseSelect,
    TAppearance.kMenulistButton, TAppearance.kSearchField, TAppearance.kListbox]);
end;

{ --- colours }

{ accent-color, with which a page can colour its controls }
procedure SetAccent(var Look: TControlLook; Style: TComputedStyle);
var
  Color: TColor;
begin
  Look.HasAccent := (Style.AccentColor <> nil) and not ((Style.AccentColor is TCSSIdentifierValue)
    and (TCSSIdentifierValue(Style.AccentColor).ValueID = Kw.kAuto));
  if not Look.HasAccent then
    Exit;
  Color := ResolveColor(Style.AccentColor, Style.CurrentColor);
  { a control cannot be half transparent, so the colour is mixed with that of the page }
  Look.Accent := Color.Rgb;
  if not Color.IsOpaque then
    Look.Accent := GetResultingPaintColor(Look.Accent, ColorFromKeyword(Kw.kCanvas, Style.DarkColorScheme).Rgb);
end;

{ the scheme changes if the colour that the page wants could hardly be seen otherwise }
procedure ChooseScheme(var Look: TControlLook; Part: TNativeThemePart);
var
  OnThis, OnOther: Single;
begin
  if not Look.HasAccent then
    Exit;
  { how well is it seen on a light and on a dark control? }
  OnThis := GetContrastRatio(Look.Accent, AccentBackground(Part, Look.IsDisabled, Look.IsDark));
  OnOther := GetContrastRatio(Look.Accent, AccentBackground(Part, Look.IsDisabled, not Look.IsDark));
  { only if it is bad here and better there }
  if (OnThis < kMinimumVisibleContrastRatio) and (OnThis < OnOther) then
    Look.IsDark := not Look.IsDark;
end;

{ what all controls have in common }
function LookOf(Element: TElement; Style: TComputedStyle): TControlLook;
var
  Control: TElement;
begin
  Result := Default(TControlLook);
  Control := Element;
  { a part of a control is disabled if the control is }
  if ShadowPartOf(Element) <> TShadowPart.kPlain then
    Control := Element.ShadowHost;
  Result.IsDisabled := IsDisabled(Control);
  Result.IsDark := Style.DarkColorScheme;
  Result.Zoom := Style.EffectiveZoom;
  SetAccent(Result, Style);
end;

{ --- check boxes and radio buttons }

procedure PaintCheckable(Context: TPaintRecorder; Element: TElement; Style: TComputedStyle; const Rect: TRect);
var
  Look: TControlLook;
  R: TRect;
  IsOn: Boolean;
  Part: TNativeThemePart;
begin
  Look := LookOf(Element, Style);
  { is the check mark or the dot shown? }
  IsOn := (Element.HTMLTag = kInputTag) and IsChecked(Element);
  Part := kRadioPart;
  if Style.EffectiveAppearance = TAppearance.kCheckbox then
    Part := kCheckboxPart;
  { the accent is only used for one that is on }
  if IsOn and not Look.IsDisabled then
    ChooseScheme(Look, Part);
  R := Rect;
  Context.Save;
  { drawn in its ordinary size and then made larger }
  if Look.Zoom <> 1 then
  begin
    R.Width := Trunc(R.Width / Look.Zoom);
    R.Height := Trunc(R.Height / Look.Zoom);
    Context.Translate(R.X, R.Y);
    Context.Scale(Look.Zoom, Look.Zoom);
    { around its corner }
    Context.Translate(-R.X, -R.Y);
  end;
  if Part = kCheckboxPart then
    PaintCheckbox(Context, R, Look, IsOn, False)
  else
    PaintRadio(Context, R, Look, IsOn);
  Context.Restore;
end;

{ --- lists that open }

{ the triangle at the end of a select }
procedure PaintArrow(Context: TPaintRecorder; Style: TComputedStyle; const Rect: TRect);
var
  Arrow: TMenuListArrow;
  Mode: TWritingDirectionMode;
  Border: TPhysicalBoxStrut;
  Box, Size: Single;
  AtStart, AtEnd: LongInt;
begin
  Mode := Style.GetWritingDirection;
  Border := Style.UsedBorderWidths;
  { as large as the place that layout leaves for it }
  Box := kArrowButtonWidth * Max(Style.EffectiveZoom, 1);
  { the arrow is smaller than its place }
  Size := 8 * (Box / kArrowButtonWidth);
  Arrow := Default(TMenuListArrow);
  { lines from top to bottom: it points down }
  if Mode.BlockEnd = TPhysicalDirection.kDown then
  begin
    Arrow.Direction := kArrowDown;
    { at the end of the text, within the border }
    AtStart := Rect.X + Border.Left.Floor;
    AtEnd := Rect.Right - Border.Right.Floor;
    Arrow.Y := Rect.Y + Rect.Height div 2;
    if Mode.InlineEnd = TPhysicalDirection.kLeft then
      Arrow.X := Trunc(AtStart + (Box - Size) / 2)
    else
      Arrow.X := Trunc(AtEnd - (Box + Size) / 2);
  end
  { vertical text: it points to the next line }
  else
  begin
    Arrow.Direction := kArrowLeft;
    if Mode.BlockEnd = TPhysicalDirection.kRight then
      Arrow.Direction := kArrowRight;
    AtStart := Rect.Y + Border.Bottom.Floor;
    AtEnd := Rect.Bottom - Border.Top.Floor;
    Arrow.X := Rect.X + Rect.Width div 2;
    if Mode.InlineEnd = TPhysicalDirection.kUp then
      Arrow.Y := Trunc(AtStart + (Box - Size) / 2)
    else
      Arrow.Y := Trunc(AtEnd - (Box + Size) / 2);
  end;
  Arrow.Size := Trunc(Size);
  Arrow.Color := Style.CurrentColor.Rgb;
  PaintMenuListArrow(Context, Rect, Arrow);
end;

{ a control with a colour of its own is not filled by the theme }
function HasBackgroundColor(Style: TComputedStyle): Boolean;
begin
  Result := not ResolveColor(Style.BackgroundColor, Style.CurrentColor).IsFullyTransparent;
end;

{ --- sliders }

{ the part of a control, and how far it is from it and from the box that contains it }
function FindPart(Fragment: TPhysicalBoxFragment; Part: TShadowPart; var FromControl, FromParent: TPhysicalOffset):
  TPhysicalBoxFragment;
var
  I: LongInt;
  Child: TPhysicalBoxFragment;
  Before: TPhysicalOffset;
begin
  Before := FromControl;
  for I := 0 to High(Fragment.Children) do
    { the parts of a control are boxes in it that no page sees }
    if Fragment.Children[I].Fragment.IsBox then
    begin
      Child := TPhysicalBoxFragment(Fragment.Children[I].Fragment);
      FromParent := Fragment.Children[I].Offset;
      FromControl := Before + FromParent;
      if ShadowPartOf(Child.LayoutObject.Node) = Part then
        Exit(Child);
      { or further inside }
      Result := FindPart(Child, Part, FromControl, FromParent);
      if Result <> nil then
        Exit;
    end;
  Result := nil;
end;

{ little marks for the values that a datalist names }
procedure PaintSliderTicks(Context: TPaintRecorder; Fragment, Thumb: TPhysicalBoxFragment; const Rect: TPhysicalRect);
const
  kTickLength = 4;
  kTickWidth = 1;
  kFromCenter = 7;
var
  Ticks: TArray<Double>;
  Style: TComputedStyle;
  Mode: TWritingDirectionMode;
  IsHorizontal, IsFlipped: Boolean;
  Track: TPhysicalBoxFragment;
  Offset, Ignored: TPhysicalOffset;
  Snapped: TRect;
  R: TRectF;
  Center, Width, Length: Single;
  Margin, Range, I: LongInt;
  Ratio, Place: Double;

  { half of the thumb is beyond the first and the last tick }
  function MarginOf(Start: LongInt; Size: TLayoutUnit): LongInt;
  begin
    { in the middle of the thumb when it is there }
    Result := Trunc(Start + (Size.Floor - Width) / 2.0);
  end;

begin
  { where they are, from 0 to 1 }
  Ticks := SliderTicks(TElement(Fragment.LayoutObject.Node));
  if Ticks = nil then
    Exit;
  { they lie along the track }
  Offset := Rect.Offset;
  Track := FindPart(Fragment, TShadowPart.kSliderTrack, Offset, Ignored);
  if (Track = nil) or (Thumb = nil) then
    Exit;
  Style := Fragment.Style;
  Mode := Style.GetWritingDirection;
  { a slider can be vertical because of the text or by its look }
  IsHorizontal := Mode.IsHorizontal and (Style.EffectiveAppearance <> TAppearance.kSliderVertical);
  Snapped := ToPixelSnappedRect(Rect);
  Width := kTickWidth * Style.EffectiveZoom;
  Length := kTickLength * Style.EffectiveZoom;
  Center := kFromCenter * Style.EffectiveZoom;
  if IsHorizontal then
  begin
    { below the track }
    R := TRectF.Create(0, Floor(Snapped.Y + Snapped.Height / 2.0 + Center), Floor(Width), Floor(Length));
    Margin := MarginOf(Offset.Left.Ceil, Thumb.Size.Width);
    Range := Track.Size.Width.Floor - Thumb.Size.Width.Floor;
  { the thumb cannot go beyond the ends, so neither do the ticks }
  end
  { on the side of the track where the next line would be }
  else
  begin
    if IsHorizontalTypographicMode(Mode.WritingMode) and (Mode.LineUnder = TPhysicalDirection.kLeft) then
      R := TRectF.Create(Floor(Snapped.X + Snapped.Width / 2.0 - Center - Length), 0, Floor(Length), Floor(Width))
    else
      R := TRectF.Create(Floor(Snapped.X + Snapped.Width / 2.0 + Center), 0, Floor(Length), Floor(Width));
    Margin := MarginOf(Offset.Top.Ceil, Thumb.Size.Height);
    Range := Track.Size.Height.Floor - Thumb.Size.Height.Floor;
  end;
  { a slider that is only vertical by its look has its highest value at the top }
  IsFlipped := not IsHorizontal and Mode.IsHorizontal
    or (Mode.InlineEnd in [TPhysicalDirection.kLeft, TPhysicalDirection.kUp]);
  for I := 0 to High(Ticks) do
  begin
    Ratio := Ticks[I];
    if IsFlipped then
      Ratio := 1 - Ratio;
    Place := Floor(Margin + Range * Ratio + 0.5);
    if IsHorizontal then
      R.X := Place
    else
      R.Y := Place;
    Context.FillRect(R, Style.CurrentColor);
  end;
end;

procedure PaintSlider(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Style: TComputedStyle;
  Slider: TSliderLook;
  Look: TControlLook;
  Thumb: TPhysicalBoxFragment;
  Ignored, Offset: TPhysicalOffset;
  Mode: TWritingDirectionMode;
begin
  { the track, with a part in the accent colour up to the thumb }
  Style := Fragment.Style;
  Mode := Style.GetWritingDirection;
  Slider := Default(TSliderLook);
  Slider.IsVertical := not Mode.IsHorizontal or (Style.EffectiveAppearance = TAppearance.kSliderVertical);
  { which end is the lowest value? }
  Slider.IsRightToLeft := Mode.IsRtl or Mode.IsHorizontal and Slider.IsVertical;
  { from the bottom to the top }
  if Mode.WritingMode = TWritingMode.kSidewaysLr then
    Slider.IsRightToLeft := not Slider.IsRightToLeft;
  Ignored := Default(TPhysicalOffset);
  Offset := Ignored;
  { the thumb is a box of its own and draws itself later }
  Thumb := FindPart(Fragment, TShadowPart.kSliderThumb, Ignored, Offset);
  PaintSliderTicks(Context, Fragment, Thumb, Rect);
  if Thumb <> nil then
  begin
    { where it is, for the end of the coloured part }
    Slider.ThumbX := (Offset.Left + Fragment.Border.Left + Fragment.Padding.Left).Round;
    Slider.ThumbY := (Offset.Top + Fragment.Border.Top + Fragment.Padding.Top).Round;
  end;
  Look := LookOf(TElement(Fragment.LayoutObject.Node), Style);
  if not Look.IsDisabled then
    ChooseScheme(Look, kSliderTrackPart);
  PaintSliderTrack(Context, ToPixelSnappedRect(Rect), Look, Slider);
end;

{ --- progress bars }

{ negative: there is no value, and nobody knows how long it takes }
procedure PaintProgress(Context: TPaintRecorder; Element: TElement; Style: TComputedStyle; const Rect: TRect);
const
  { of these one moves to and fro }
  kPieces = 5;
var
  Look: TControlLook;
  Position: Double;
  Value: TRect;
begin
  Position := ProgressPosition(Element);
  { the part that is filled }
  Value := Rect;
  if Style.IsHorizontalWritingMode then
  begin
    if Position >= 0 then
      Value.Width := Trunc(Value.Width * Position)
    else
      Value.Width := Value.Width div kPieces;
  end
  else if Position >= 0 then
    Value.Height := Trunc(Value.Height * Position)
  else
    Value.Height := Value.Height div kPieces;
  Look := LookOf(Element, Style);
  ChooseScheme(Look, kProgressBarPart);
  { the bar is drawn from the left or the top, and turned over if it has to start elsewhere }
  Context.Save;
  case Style.GetWritingDirection.InlineEnd of
    TPhysicalDirection.kLeft:
      begin
        Context.Translate(2 * Rect.X + Rect.Width, 0);
        Context.Scale(-1, 1);
      end;
    TPhysicalDirection.kUp:
      begin
        Context.Translate(0, 2 * Rect.Y + Rect.Height);
        Context.Scale(1, -1);
      end;
  end;
  if not Rect.IsEmpty then
    PaintProgressBar(Context, Rect, Look, Value, Position >= 0, Style.IsHorizontalWritingMode);
  Context.Restore;
end;

{ --- the corner of what can be made larger }

function IsResizerOnLeft(Style: TComputedStyle): Boolean;
begin
  Result := Style.IsHorizontalWritingMode and Style.GetWritingDirection.IsRtl;
end;

function ResizerCorner(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset): TRect;
var
  Size: TSize;
begin
  { whole pixels, within the border }
  Size := ToPixelSnappedRect(TPhysicalRect.Create(Offset, Fragment.Size)).Size;
  Result := TRect.Create(0, Trunc(Size.Height - kArrowButtonWidth - Fragment.Border.Bottom.ToFloat),
    kArrowButtonWidth, kArrowButtonWidth);
  if IsResizerOnLeft(Fragment.Style) then
    Result.X := Fragment.Border.Left.ToInt
  else
    Result.X := Trunc(Size.Width - kArrowButtonWidth - Fragment.Border.Right.ToFloat);
  Result.Offset(Offset.Left.Round, Offset.Top.Round);
end;

{ two slanting lines }
procedure PaintResizer(Context: TPaintRecorder; const Corner: TRect; IsOnLeft: Boolean);
var
  { where the lines begin and end: near the corner, in the middle and at three quarters }
  EdgeX, HalfX, QuarterX, EdgeY, HalfY, QuarterY, Outwards: LongInt;

  { X and Y: moved so far, for the light lines }
  procedure DrawLines(Color: TSkColor; X, Y: LongInt);
  var
    Path: TSkPathBuilder;
    Flags: TPaintFlags;
  begin
    Path.MoveTo(EdgeX, HalfY + Y);
    Path.LineTo(HalfX + X, EdgeY);
    Path.MoveTo(EdgeX, QuarterY + Y);
    Path.LineTo(QuarterX + X, EdgeY);
    Flags := TPaintFlags.Make(TSkColor4f.FromSkColor(Color));
    Flags.Paint.Style := kSkStroke;
    Flags.Paint.StrokeWidth := 1;
    Context.DrawPath(Path.Detach, Flags);
  end;

begin
  { the same, seen in a mirror }
  if IsOnLeft then
  begin
    EdgeX := Corner.X + 1;
    HalfX := Corner.Right - Corner.Width div 2;
    QuarterX := Corner.Right - Corner.Width * 3 div 4;
    Outwards := -1;
  end
  else
  begin
    EdgeX := Corner.Right - 1;
    HalfX := Corner.X + Corner.Width div 2;
    QuarterX := Corner.X + Corner.Width * 3 div 4;
    Outwards := 1;
  end;
  EdgeY := Corner.Bottom - 1;
  HalfY := Corner.Y + Corner.Height div 2;
  QuarterY := Corner.Y + Corner.Height * 3 div 4;
  { a light line beside each dark one, so that they are seen on every background }
  DrawLines($99000000, 0, 0);
  DrawLines($99FFFFFF, Outwards, 1);
end;

{ That which empties a search field. Chromium has a picture of it for each colour scheme. }
procedure PaintCross(Context: TPaintRecorder; const Rect: TRect; IsDark: Boolean);
const
  kColors: array[Boolean] of TSkColor = ($FF5F6368, $FFBDC1C6);
var
  Path: TSkPathBuilder;
  Flags: TPaintFlags;
begin
  Path.MoveTo(Rect.X + 1, Rect.Y + 1);
  Path.LineTo(Rect.Right - 1, Rect.Bottom - 1);
  Path.MoveTo(Rect.Right - 1, Rect.Y + 1);
  Path.LineTo(Rect.X + 1, Rect.Bottom - 1);
  Flags := TPaintFlags.Make(TSkColor4f.FromSkColor(kColors[IsDark]));
  Flags.Paint.Style := kSkStroke;
  Flags.Paint.StrokeWidth := Rect.Width / 6;
  Flags.Paint.AntiAlias := True;
  Context.DrawPath(Path.Detach, Flags);
end;

{ --- all }

{ True: the look of the system replaces background and border }
function PaintTheme(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect): Boolean;
var
  Style: TComputedStyle;
  Element: TElement;
  R: TRect;
  Look: TControlLook;
begin
  Style := Fragment.Style;
  { only elements have a look like this }
  Element := TElement(Fragment.LayoutObject.Node);
  R := ToPixelSnappedRect(Rect);
  Result := True;
  case Style.EffectiveAppearance of
    TAppearance.kCheckbox, TAppearance.kRadio:
      PaintCheckable(Context, Element, Style, R);
    TAppearance.kPushButton, TAppearance.kSquareButton, TAppearance.kButton:
      PaintButton(Context, R, LookOf(Element, Style));
    TAppearance.kInnerSpinButton:
      begin
        Look := LookOf(Element, Style);
        { the arrows of a number that cannot be changed }
        Look.IsDisabled := Look.IsDisabled or Element.ShadowHost.HasAttribute(TQualifiedName(kReadonlyAttr));
        PaintInnerSpinButton(Context, R, Look, Style.IsHorizontalWritingMode);
      end;
    { a select with round corners draws its own box, but the arrow is the same }
    TAppearance.kMenulist:
      begin
        if not HasBorderRadius(Style) then
          PaintTextField(Context, R, LookOf(Element, Style), HasBackgroundColor(Style), Style.HasBorder);
        PaintArrow(Context, Style, R);
      end;
    TAppearance.kProgressBar:
      PaintProgress(Context, Element, Style, R);
    TAppearance.kSliderHorizontal, TAppearance.kSliderVertical:
      PaintSlider(Context, Fragment, Rect);
    TAppearance.kSliderThumbHorizontal, TAppearance.kSliderThumbVertical:
      begin
        Look := LookOf(Element, Style);
        if not Look.IsDisabled then
          ChooseScheme(Look, kSliderThumbPart);
        PaintSliderThumb(Context, R, Look);
      end;
    TAppearance.kTextField, TAppearance.kTextArea, TAppearance.kSearchField:
      { a field that the page has changed too much looks like a box }
      if HasBorderRadius(Style) or Style.HasBackgroundImage then
        Result := False
      else
        PaintTextField(Context, R, LookOf(Element, Style), HasBackgroundColor(Style), True);
    TAppearance.kSearchFieldCancelButton: PaintCross(Context, R, Style.DarkColorScheme);
  else
    Result := False;
  end;
end;

{ a select with a look of its own still gets its arrow }
procedure PaintThemeDecorations(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
begin
  if Fragment.Style.EffectiveAppearance = TAppearance.kMenulistButton then
    PaintArrow(Context, Fragment.Style, ToPixelSnappedRect(Rect));
end;

end.
