{ blink.box_painter - the background of a box and its shadows. After Chromium 150's
  third_party/blink/renderer/core/paint/box_painter_base.cc, box_decoration_data.cc, rounded_inner_rect_clipper.cc and
  the decorations of box_fragment_painter.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is
  different here:
  - A background that moves with the content of its box (background-attachment: local) lies as if nothing were scrolled,
    in the box itself.
  - Not here: border-shape, animated colours, dark mode, printing, and scrolling backgrounds as layers of their own.
  - Not here yet: masks that count how bright they are, and masks of SVG. }
unit blink.box_painter;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, blink.color, blink.computed_style, blink.css_value, blink.fill_layer, blink.background_geometry,
  blink.box_border_painter, blink.float_rounded_rect, blink.layout_geometry, cc.paint_image, cc.paint_op_buffer,
  skia.blend_mode;

type
  { draws the letters of a box, for background-clip: text }
  TPaintTextMask = procedure(const MaskRect: TRect) of object;
  { draws the element mask that Url names, for something with the box Box }
  TPaintSVGMask = procedure(Url: TCSSValue; const Box: TRectF; Zoom: Single; Composite: TSkBlendMode;
    AppliesType: Boolean) of object;

  { a background, and the box that it is for }
  TBoxBackground = record
    Context: TPaintRecorder;
    Style: TComputedStyle;
    Geometry: TBackgroundContext;
    Layers: TFillLayers;
    Color: TColor;
    Bleed: TBleedAvoidance;
    { the start and the end of an inline are perhaps on other lines }
    Sides: TBoxSides;
    IsScrollContainer: Boolean;
    { what is drawn is the box as large as all that can be scrolled to in it, and it moves with that }
    IsInContents: Boolean;
    { of a scroll container: the same rectangle, for the layers that move if the others do not }
    ScrolledRect: TPhysicalRect;
    { nil if there is no text to clip to }
    OnPaintText: TPaintTextMask;
    OnPaintSVGMask: TPaintSVGMask;
    { the inline is on several lines, and this piece is so large }
    HasMultipleBoxes: Boolean;
    PieceSize: TPhysicalSize;
    class function Create(AContext: TPaintRecorder; AStyle: TComputedStyle; const AGeometry: TBackgroundContext):
      TBoxBackground; static;
    procedure PaintLayer(const Layer: TFillLayer; const Rect: TPhysicalRect);
    { the same if it is one of a mask }
    procedure PaintMaskLayer(const Layer: TFillLayer; const Rect: TPhysicalRect);
    { from the back to the front }
    procedure Paint(const Rect: TPhysicalRect);
  end;

procedure PaintNormalBoxShadow(Context: TPaintRecorder; const Rect: TPhysicalRect; Style: TComputedStyle;
  Sides: TBoxSides = kAllSides; BackgroundIsSkipped: Boolean = False);
procedure PaintInsetBoxShadow(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Sides: TBoxSides = kAllSides);
{ the same if the border is not its own, as with cells of a table. InnerRect: what is within it }
procedure PaintInsetBoxShadowWithin(Context: TPaintRecorder; const InnerRect: TPhysicalRect; Style: TComputedStyle);
{ how far from a box its shadows can be seen }
function BoxShadowOutsets(Style: TComputedStyle): TOutsetsF;
{ IsAlwaysClipped: such as a picture with a background }
function BleedAvoidanceFor(Style: TComputedStyle; const Layers: TFillLayers; const Color: TColor;
  PaintsBorder, IsAlwaysClipped: Boolean): TBleedAvoidance;
{ clips to R, also if its corners do not fit into it. Outer is the box around it }
procedure ClipToRoundedInner(Context: TPaintRecorder; const Outer: TPhysicalRect; const R: TFloatRoundedRect);
{ Last: the one furthest back that can be seen. True if they must be put together before they go on what is there }
function NeedOwnLayer(const Layers: TFillLayers; out Last: LongInt): Boolean;
{ of image-rendering }
function ImageQualityOf(Style: TComputedStyle): TFilterQuality;

implementation

uses
  Math, blink.css_primitive_value, blink.css_value_keywords, blink.css_values,
  blink.graphics_context, blink.image, blink.layout_style, blink.layout_unit, blink.shadow,
  blink.style_color, skia.color, skia.color_filter;

type
  Kw = TCSSValueID;

function ImageQualityOf(Style: TComputedStyle): TFilterQuality;
begin
  case Style.ImageRendering of
    Kw.kPixelated, Kw.kCrispEdges, Kw.kOptimizeSpeed: Result := kFilterNone;
    Kw.kWebkitOptimizeContrast: Result := kFilterLow;
  else
    Result := kFilterMedium;
  end;
end;

{ --- shadows }

function BoxShadowOutsets(Style: TComputedStyle): TOutsetsF;
var
  Shadows: TShadows;
  I: LongInt;
begin
  Result := TOutsetsF.Create(0);
  Shadows := ShadowsOf(Style.BoxShadow, Style);
  for I := 0 to High(Shadows) do
    if not Shadows[I].IsInset then
      Result.SetToMax(Shadows[I].Outsets);
end;

procedure ApplySpread(var R: TFloatRoundedRect; Spread: Single);
begin
  if Spread = 0 then
    Exit;
  R.OutsetWithCornerCorrection(TOutsetsF.Create(Spread));
  R.ConstrainRadii;
end;

{ sides that are not drawn here get no shadow }
procedure ClipToSides(Context: TPaintRecorder; const Border: TRectF; const Shadow: TShadow; Sides: TBoxSides);
var
  Outsets: TOutsetsF;
  Keep: TRectF;
begin
  Outsets := Shadow.Outsets;
  if not (kLeftSide in Sides) then
    Outsets.Left := 0;
  if not (kTopSide in Sides) then
    Outsets.Top := 0;
  if not (kRightSide in Sides) then
    Outsets.Right := 0;
  if not (kBottomSide in Sides) then
    Outsets.Bottom := 0;
  Keep := Border;
  Keep.Outset(Outsets);
  Context.Clip(Keep);
end;

procedure AdjustForSides(var R: TRectF; const Shadow: TShadow; Sides: TBoxSides);
var
  By: Single;
begin
  if not (kLeftSide in Sides) then
  begin
    By := Max(Shadow.X, 0) + Shadow.Blur;
    R.Offset(-By, 0);
    R.Width := R.Width + By;
  end;
  if not (kTopSide in Sides) then
  begin
    By := Max(Shadow.Y, 0) + Shadow.Blur;
    R.Offset(0, -By);
    R.Height := R.Height + By;
  end;
  if not (kRightSide in Sides) then
  begin
    By := Min(Shadow.X, 0) - Shadow.Blur;
    R.Width := R.Width - By;
  end;
  if not (kBottomSide in Sides) then
  begin
    By := Min(Shadow.Y, 0) - Shadow.Blur;
    R.Height := R.Height - By;
  end;
end;

procedure PaintNormalBoxShadow(Context: TPaintRecorder; const Rect: TPhysicalRect; Style: TComputedStyle;
  Sides: TBoxSides; BackgroundIsSkipped: Boolean);
var
  Shadows: TShadows;
  I: LongInt;
  Border, Hole, Shape: TFloatRoundedRect;
  Fill: TRectF;
  IsSaved: Boolean;
begin
  Shadows := ShadowsOf(Style.BoxShadow, Style);
  if Shadows = nil then
    Exit;
  Border := SnappedRoundedBorder(Style, Rect, Sides);
  IsSaved := False;
  for I := High(Shadows) downto 0 do
  begin
    if Shadows[I].IsInset or Shadows[I].IsObscured then
      Continue;
    Fill := Border.Rect;
    Fill.Outset(Shadows[I].Spread);
    if Fill.IsEmpty then
      Continue;
    if not IsSaved then
    begin
      IsSaved := True;
      Context.Save;
      { there is none under the box }
      Hole := Border;
      if not BackgroundIsSkipped and ResolveColor(Style.BackgroundColor, Style.CurrentColor).IsOpaque then
        Hole.Inset(1);
      if not Hole.IsEmpty then
        if HasBorderRadius(Style) then
          Context.ClipOutRounded(Hole)
        else
          Context.ClipOut(Hole.Rect);
    end;
    Fill := Border.Rect;
    if Sides <> kAllSides then
    begin
      Context.Save;
      ClipToSides(Context, Border.Rect, Shadows[I], Sides);
      AdjustForSides(Fill, Shadows[I], Sides);
    end;
    if HasBorderRadius(Style) then
    begin
      Shape := TFloatRoundedRect.Create(Fill, Border.Radii);
      ApplySpread(Shape, Shadows[I].Spread);
      Context.FillRoundedRect(Shape, TColor.FromRGB(0, 0, 0), Shadows[I].Looper);
    end
    else
    begin
      Fill.Outset(Shadows[I].Spread);
      Context.FillRect(Fill, TColor.FromRGB(0, 0, 0), Shadows[I].Looper);
    end;
    if Sides <> kAllSides then
      Context.Restore;
  end;
  if IsSaved then
    Context.Restore;
end;

procedure PaintInset(Context: TPaintRecorder; const Bounds: TFloatRoundedRect; Style: TComputedStyle;
  Sides: TBoxSides);
var
  Shadows: TShadows;
  I: LongInt;
  Hole: TFloatRoundedRect;
  Inner, Outer, Moved: TRectF;
begin
  Shadows := ShadowsOf(Style.BoxShadow, Style);
  for I := High(Shadows) downto 0 do
  begin
    if not Shadows[I].IsInset or Shadows[I].IsObscured then
      Continue;
    Inner := Bounds.Rect;
    AdjustForSides(Inner, Shadows[I], Sides);
    Hole := TFloatRoundedRect.Create(Inner, Bounds.Radii);
    ApplySpread(Hole, -Shadows[I].Spread);
    if Hole.IsEmpty then
    begin
      Context.FillRoundedRect(Bounds, Shadows[I].Color);
      Continue;
    end;
    Context.Save;
    if Bounds.IsRounded then
      Context.ClipRounded(Bounds)
    else
      Context.Clip(Bounds.Rect);
    { something with a hole throws the shadow into the hole }
    Outer := Bounds.Rect;
    Outer.Outset(Shadows[I].Blur);
    if Shadows[I].Spread < 0 then
      Outer.Outset(-Shadows[I].Spread);
    Moved := Outer;
    Moved.Offset(-Shadows[I].X, -Shadows[I].Y);
    Outer.Union(Moved);
    Context.FillRectWithRoundedHole(Outer, Hole, Shadows[I].Color.MakeOpaque, Shadows[I].Looper);
    Context.Restore;
  end;
end;

procedure PaintInsetBoxShadow(Context: TPaintRecorder; const BorderRect: TPhysicalRect; Style: TComputedStyle;
  Sides: TBoxSides);
begin
  PaintInset(Context, SnappedRoundedInnerBorder(Style, BorderRect, Sides), Style, Sides);
end;

procedure PaintInsetBoxShadowWithin(Context: TPaintRecorder; const InnerRect: TPhysicalRect; Style: TComputedStyle);
begin
  PaintInset(Context, SnappedRoundedBorder(Style, InnerRect), Style, kAllSides);
end;

{ --- the background }

function BleedAvoidanceFor(Style: TComputedStyle; const Layers: TFillLayers; const Color: TColor;
  PaintsBorder, IsAlwaysClipped: Boolean): TBleedAvoidance;
var
  Edges: TBorderEdges;
  Side: TBoxSide;
  IsRound: Boolean;
begin
  IsRound := HasBorderRadius(Style);
  if not PaintsBorder or not IsRound then
  begin
    if IsAlwaysClipped then
      Exit(kBleedClipOnly);
    if IsRound and not Layers[0].Image.IsNone and (not Color.IsFullyTransparent or (Length(Layers) > 1))
      and not Layers[0].ImageOccludesNextLayers then
      Exit(kBleedClipLayer);
    Exit(kBleedNone);
  end;
  Edges := BorderEdgesOf(Style);
  for Side := Low(TBoxSide) to High(TBoxSide) do
    if not Edges[Side].ObscuresBackgroundEdge then
      Exit(kBleedClipLayer);
  Result := kBleedShrinkBackground;
end;

procedure ClipToRoundedInner(Context: TPaintRecorder; const Outer: TPhysicalRect; const R: TFloatRoundedRect);
var
  Left, Top, Right, Bottom: Single;
  Radii: TCornerRadii;
begin
  if R.IsRenderable then
  begin
    Context.ClipRounded(R);
    Exit;
  end;
  Left := Outer.Left.ToFloat;
  Top := Outer.Top.ToFloat;
  Right := Outer.Right.ToFloat;
  Bottom := Outer.Bottom.ToFloat;
  { a rectangle for each corner that has only that one }
  if not R.Radii.TopLeft.IsEmpty or not R.Radii.BottomRight.IsEmpty then
  begin
    Radii := Default(TCornerRadii);
    Radii.TopLeft := R.Radii.TopLeft;
    Context.ClipRounded(TFloatRoundedRect.Create(TRectF.Create(R.Rect.X, R.Rect.Y, Right - R.Rect.X,
      Bottom - R.Rect.Y), Radii));
    Radii := Default(TCornerRadii);
    Radii.BottomRight := R.Radii.BottomRight;
    Context.ClipRounded(TFloatRoundedRect.Create(TRectF.Create(Left, Top, R.Rect.Right - Left,
      R.Rect.Bottom - Top), Radii));
  end;
  if not R.Radii.TopRight.IsEmpty or not R.Radii.BottomLeft.IsEmpty then
  begin
    Radii := Default(TCornerRadii);
    Radii.TopRight := R.Radii.TopRight;
    Context.ClipRounded(TFloatRoundedRect.Create(TRectF.Create(Left, R.Rect.Y, R.Rect.Right - Left,
      Bottom - R.Rect.Y), Radii));
    Radii := Default(TCornerRadii);
    Radii.BottomLeft := R.Radii.BottomLeft;
    Context.ClipRounded(TFloatRoundedRect.Create(TRectF.Create(R.Rect.X, Top, Right - R.Rect.X,
      R.Rect.Bottom - Top), Radii));
  end;
end;

{ sides that are nearly whole pixels are made so }
function SnapSourceRect(const R: TRectF): TRectF;
var
  Whole: TRect;

  function IsNearlyWhole(Value: Single): Boolean;
  begin
    Result := Abs(Floor(Value + 0.5) - Value) <= TLayoutUnit.Epsilon;
  end;

begin
  Result := R;
  if IsNearlyWhole(R.X) and IsNearlyWhole(R.Y) and IsNearlyWhole(R.Right) and IsNearlyWhole(R.Bottom) then
  begin
    Whole := ToRoundedRect(R);
    if not Whole.IsEmpty then
      Result := TRectF.Create(Whole);
  end;
end;

{ the part of the picture to be drawn, if one tile is enough for Dest }
function GetSingleTile(const Geometry: TBackgroundGeometry; const Dest: TPhysicalRect; const Image: IImage;
  out Src: TRectF): Boolean;
var
  Tile: TPhysicalRect;
  InTile: TPhysicalOffset;
  Whole: TSizeF;
  ScaleX, ScaleY: Single;
begin
  Tile := TPhysicalRect.Create(Geometry.SnappedDest.Offset + Geometry.Phase, Geometry.TileSize);
  if not Tile.Contains(Dest) then
    Exit(False);
  InTile := Dest.Offset - Tile.Offset;
  if not Image.HasIntrinsicSize then
    Src := TPhysicalRect.Create(InTile, Geometry.SnappedDest.Size).ToRectF
  else
  begin
    Whole := Image.Size;
    ScaleX := Geometry.TileSize.Width / Whole.Width;
    ScaleY := Geometry.TileSize.Height / Whole.Height;
    Src := SnapSourceRect(TRectF.Create(InTile.Left / ScaleX, InTile.Top / ScaleY, Dest.Width / ScaleX,
      Dest.Height / ScaleY));
  end;
  Result := True;
end;

{ where one tile would go }
function SubsetDest(const Geometry: TBackgroundGeometry; const Image: IImage): TPhysicalRect;
begin
  Result.Offset := Geometry.SnappedDest.Offset;
  if Image.HasIntrinsicSize then
    Result.Size := Geometry.Dest.Size
  else
    Result.Size := Geometry.SnappedDest.Size;
end;

procedure DrawTiledBackground(Context: TPaintRecorder; const Image: IImage; const Geometry: TBackgroundGeometry;
  Blend: TSkBlendMode; Quality: TFilterQuality);
var
  Src, Dest: TRectF;
  Tiling: TImageTiling;
  Whole: TSizeF;
  Corner: TPhysicalOffset;

  { a picture that nearly fills it fills it }
  function TileSide(const Tile, Snapped: TLayoutUnit): Single;
  begin
    if (Tile - Snapped).Abs.ToFloat <= 0.5 then
      Result := Snapped.ToFloat
    else
      Result := Tile.ToFloat;
  end;

begin
  Dest := Geometry.SnappedDest.ToRectF;
  if GetSingleTile(Geometry, TPhysicalRect.Create(Geometry.SnappedDest.Offset, Geometry.Dest.Size), Image, Src) then
  begin
    Image.Draw(Context, Dest, Src, Blend, Quality);
    Exit;
  end;
  Whole := Image.Size;
  Tiling.ImageRect := TRectF.Create(0, 0, Whole.Width, Whole.Height);
  Corner := Geometry.SnappedDest.Offset + Geometry.Phase;
  Tiling.Phase := TPointF.Create(Corner.Left.ToFloat, Corner.Top.ToFloat);
  Tiling.Spacing := TSizeF.Create(Geometry.Spacing.Width.ToFloat, Geometry.Spacing.Height.ToFloat);
  Tiling.Scale.X := TileSide(Geometry.TileSize.Width, Geometry.SnappedDest.Width) / Whole.Width;
  Tiling.Scale.Y := TileSide(Geometry.TileSize.Height, Geometry.SnappedDest.Height) / Whole.Height;
  Image.DrawTiled(Context, Dest, Tiling, Blend, Quality);
end;

{ TBoxBackground }

class function TBoxBackground.Create(AContext: TPaintRecorder; AStyle: TComputedStyle;
  const AGeometry: TBackgroundContext): TBoxBackground;
begin
  Result := Default(TBoxBackground);
  Result.Context := AContext;
  Result.Style := AStyle;
  Result.Geometry := AGeometry;
  Result.Color := TColor.FromRGBA(0, 0, 0, 0);
  Result.Sides := kAllSides;
end;

{ one that is for its lightness, or an element mask, needs some care }
procedure TBoxBackground.PaintMaskLayer(const Layer: TFillLayer; const Rect: TPhysicalRect);
var
  Plain: TFillLayer;
  Blend: TSkBlendMode;
begin
  if (Layer.SVGMask = nil) and (Layer.Image.IsNone or not Layer.Image.CanRender) then
    Exit;
  Plain := Layer;
  Blend := kSkBlendSrcOver;
  if Layer.HasNext then
    Blend := Layer.Blend;
  if Layer.MaskMode = Kw.kLuminance then
  begin
    Context.BeginLayer(SkMakeLumaColorFilter, Blend);
    Blend := kSkBlendSrcOver;
    Plain.Blend := kSkBlendSrcOver;
  end;
  if Layer.SVGMask = nil then
    PaintLayer(Plain, Rect)
  else if Assigned(OnPaintSVGMask) then
  begin
    Context.Save;
    Context.Translate(Rect.Left.ToFloat, Rect.Top.ToFloat);
    OnPaintSVGMask(Layer.SVGMask, TRectF.Create(0, 0, Rect.Width.ToFloat, Rect.Height.ToFloat), Style.EffectiveZoom,
      Blend, Layer.MaskMode = Kw.kMatchSource);
    Context.Restore;
  end;
  if Layer.MaskMode = Kw.kLuminance then
    Context.EndLayer;
end;

procedure TBoxBackground.PaintLayer(const Layer: TFillLayer; const Rect: TPhysicalRect);
var
  PaintsImage, PaintsColor, IsBorderFill, IsLocal, IsRounded, IsAdjusted: Boolean;
  Image: IImage;
  Place: TBackgroundGeometry;
  Blend: TSkBlendMode;
  Quality: TFilterQuality;
  Border: TFloatRoundedRect;
  SnappedBorder, Outsets: TPhysicalBoxStrut;
  Clip: TFillBox;
  Inner, Scrolled: TPhysicalRect;
  Whole: TRect;

  { the corners that the background gets }
  function RoundedClip: TFloatRoundedRect;
  var
    Edges: TBorderEdges;
    Side: TBoxSide;
    Part: Single;
    Within: TPhysicalRect;
  begin
    Result := SnappedRoundedBorder(Style, Rect, Sides);
    if HasMultipleBoxes then
      Result.Radii := SnappedRoundedBorder(Style, TPhysicalRect.Create(Default(TPhysicalOffset),
        TPhysicalSize.Create(LayoutUnit(PieceSize.Width.Floor), LayoutUnit(PieceSize.Height.Floor))), Sides).Radii;
    if IsBorderFill and (Bleed = kBleedShrinkBackground) and not IsLocal then
    begin
      { it ends in the middle of the border }
      Edges := BorderEdgesOf(Style, Sides);
      Part := 1 / 2;
      for Side := Low(TBoxSide) to High(TBoxSide) do
        if Edges[Side].Style = kDoubleBorder then
          Part := 1 / 6;
      Result.Inset(TInsetsF.TLBR(Edges[kTopSide].UsedWidth, Edges[kLeftSide].UsedWidth,
        Edges[kBottomSide].UsedWidth, Edges[kRightSide].UsedWidth).Scaled(Part));
    end;
    Within := TPhysicalRect.Create(LayoutUnit(Result.Rect.X), LayoutUnit(Result.Rect.Y),
      LayoutUnit(Result.Rect.Width), LayoutUnit(Result.Rect.Height));
    if Layer.Clip in [kFillBoxFill, kContentFill] then
      Result := SnappedRoundedBorderWithOutsets(Style, Within, -(SnappedBorder + Geometry.Padding), Sides)
    else if (Layer.Clip = kPaddingFill) or IsLocal then
      Result := SnappedRoundedInnerBorder(Style, Within, Sides);
  end;

  { the colour, and perhaps one tile, as rectangles that are round themselves }
  function PaintAtOnce: Boolean;
  var
    ColorRect, ImageRect: TFloatRoundedRect;
    Src: TRectF;
    ForTile: TPhysicalRect;
    IsClipped, IsStrict: Boolean;
  begin
    if IsRounded then
      ColorRect := Border
    else
      ColorRect := TFloatRoundedRect.Create(ToPixelSnappedRect(Rect));
    Src := TRectF.Create(0, 0, 0, 0);
    ImageRect := ColorRect;
    if PaintsImage and (Image <> nil) then
    begin
      if not IsRounded then
        ImageRect := TFloatRoundedRect.Create(Place.SnappedDest.ToRectF);
      if not ImageRect.Rect.IsEmpty then
      begin
        if (Place.TileSize.Width.ToFloat < ImageRect.Rect.Width)
          or (Place.TileSize.Height.ToFloat < ImageRect.Rect.Height) then
          Exit(False);
        if IsRounded then
          ForTile := TPhysicalRect.Create(LayoutUnit(ImageRect.Rect.X), LayoutUnit(ImageRect.Rect.Y),
            LayoutUnit(ImageRect.Rect.Width), LayoutUnit(ImageRect.Rect.Height))
        else
          ForTile := SubsetDest(Place, Image);
        if not GetSingleTile(Place, ForTile, Image, Src) then
          Exit(False);
      end;
    end;
    IsClipped := IsRounded and not ColorRect.IsRenderable;
    if IsClipped then
    begin
      Context.Save;
      ClipToRoundedInner(Context, Rect, ColorRect);
      ColorRect.Radii := Default(TCornerRadii);
      ImageRect.Radii := Default(TCornerRadii);
    end;
    if PaintsColor then
      Context.FillRoundedRect(ColorRect, Color);
    if PaintsImage and not Src.IsEmpty then
    begin
      IsStrict := Place.TileSize <> Place.SnappedDest.Size;
      Image.DrawRounded(Context, ImageRect, Src, Blend, Quality, IsStrict);
    end;
    if IsClipped then
      Context.Restore;
    Result := True;
  end;

  procedure PaintPlain(Mode: TSkBlendMode);
  begin
    if PaintsColor then
      Context.FillRect(ToPixelSnappedRect(Scrolled), Color);
    if PaintsImage and not Place.SnappedDest.IsEmpty and not Place.TileSize.IsEmpty and (Image <> nil) then
      DrawTiledBackground(Context, Image, Place, Mode, Quality);
  end;

  { where the border is, if it fills it all }
  function BordersFillArea: Boolean;
  var
    Edges: TBorderEdges;
    Side: TBoxSide;
  begin
    Result := True;
    Edges := BorderEdgesOf(Style, Sides);
    for Side := Low(TBoxSide) to High(TBoxSide) do
      if (Edges[Side].UsedWidth <> 0) and (Edges[Side].Style in [kDottedBorder, kDashedBorder, kDoubleBorder]) then
        Result := False;
  end;

begin
  if Rect.IsEmpty then
    Exit;
  IsBorderFill := Layer.Clip in [kStrokeBoxFill, kViewBoxFill, kBorderFill];
  IsLocal := IsScrollContainer and (Layer.Attachment = Kw.kLocal);
  IsRounded := HasBorderRadius(Style) and not IsInContents and (Sides <> []) and (Layer.Clip <> kNoClipFill)
    and (IsLocal or not (IsBorderFill and BleedAvoidanceIsClipping(Bleed)));
  PaintsImage := not Layer.Image.IsNone and Layer.Image.CanRender;
  PaintsColor := not Layer.HasNext and not Color.IsFullyTransparent
    and (not PaintsImage or not Layer.ImageOccludesNextLayers);
  if not PaintsImage and not PaintsColor then
    Exit;
  Scrolled := Rect;
  if IsLocal and not IsInContents then
    Scrolled := ScrolledRect;
  IsAdjusted := Scrolled <> Rect;
  Blend := kSkBlendSrcOver;
  Quality := ImageQualityOf(Style);
  Place := Default(TBackgroundGeometry);
  if PaintsImage then
  begin
    if Layer.HasNext or not Layer.IsMask then
      Blend := Layer.Blend;
    Place.Calculate(Layer, Geometry, Scrolled);
    Image := Layer.Image.GetImage(Geometry.PositioningStyle,
      TSizeF.Create(Place.TileSize.Width.ToFloat, Place.TileSize.Height.ToFloat));
  end;
  SnappedBorder := TPhysicalBoxStrut.Create(LayoutUnit(Geometry.Border.Top.ToInt),
    LayoutUnit(Geometry.Border.Right.ToInt), LayoutUnit(Geometry.Border.Bottom.ToInt),
    LayoutUnit(Geometry.Border.Left.ToInt));
  if IsRounded then
    Border := RoundedClip
  else
    Border := Default(TFloatRoundedRect);
  if not Geometry.IsCellOfContainer and not Layer.HasNext and IsBorderFill
    and not (PaintsImage and ((Bleed = kBleedShrinkBackground) or IsAdjusted)) and PaintAtOnce then
    Exit;

  Clip := Geometry.EffectiveClip(Layer);
  Context.Save;
  if IsLocal and not IsInContents then
  begin
    Inner := Rect;
    Inner.Contract(SnappedBorder);
    Context.Clip(ToPixelSnappedRect(Inner));
  end;
  if IsRounded then
    ClipToRoundedInner(Context, Rect, Border);
  Whole := ToPixelSnappedRect(Rect);
  case Clip of
    kTextFill:
      begin
        Context.Clip(Whole);
        Context.BeginLayer(Blend);
        PaintPlain(kSkBlendSrcOver);
        Context.BeginLayer(kSkBlendDstIn);
        if Assigned(OnPaintText) then
          OnPaintText(Whole);
        Context.EndLayer;
        Context.EndLayer;
      end;
    kBorderAreaFill, kBorderAreaTextFill:
      if (Clip = kBorderAreaFill) and BordersFillArea then
      begin
        Context.ClipRounded(SnappedRoundedBorder(Style, Rect, Sides));
        Context.ClipOutRounded(SnappedRoundedInnerBorder(Style, Rect, Sides));
        PaintPlain(Blend);
      end
      else
      begin
        Context.Clip(Whole);
        Context.BeginLayer(Blend);
        PaintPlain(kSkBlendSrcOver);
        Context.BeginLayer(kSkBlendDstIn);
        PaintBorderArea(Context, Rect, Style, Bleed, Sides);
        if (Clip = kBorderAreaTextFill) and Assigned(OnPaintText) then
          OnPaintText(Whole);
        Context.EndLayer;
        Context.EndLayer;
      end;
  else
    if (Clip in [kFillBoxFill, kPaddingFill, kContentFill]) and not IsRounded then
    begin
      Outsets := SnappedBorder;
      if Clip <> kPaddingFill then
        Outsets := Outsets + Geometry.Padding;
      if not (kTopSide in Sides) then
        Outsets.Top := LayoutUnit(0);
      if not (kRightSide in Sides) then
        Outsets.Right := LayoutUnit(0);
      if not (kBottomSide in Sides) then
        Outsets.Bottom := LayoutUnit(0);
      if not (kLeftSide in Sides) then
        Outsets.Left := LayoutUnit(0);
      Inner := Scrolled;
      Inner.Contract(Outsets);
      Context.Clip(ToPixelSnappedRect(Inner));
    end;
    PaintPlain(Blend);
  end;
  Context.Restore;
end;

function NeedOwnLayer(const Layers: TFillLayers; out Last: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  Last := High(Layers);
  for I := 0 to High(Layers) do
  begin
    if not Layers[I].IsMask and (Layers[I].Blend <> kSkBlendSrcOver) then
      Result := True;
    { those behind it cannot be seen }
    if Layers[I].ClipOccludesNextLayers and Layers[I].ImageOccludesNextLayers then
    begin
      if Layers[I].Clip = kBorderFill then
        Result := False;
      Last := I;
      Break;
    end;
  end;
end;

procedure TBoxBackground.Paint(const Rect: TPhysicalRect);
var
  I, Last: LongInt;
  NeedsLayer: Boolean;
begin
  NeedsLayer := NeedOwnLayer(Layers, Last);
  if NeedsLayer then
    Context.BeginLayer(Single(1));
  for I := Last downto 0 do
    if Layers[I].IsMask then
      PaintMaskLayer(Layers[I], Rect)
    else
      PaintLayer(Layers[I], Rect);
  if NeedsLayer then
    Context.EndLayer;
end;

end.
