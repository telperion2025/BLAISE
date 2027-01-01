{ blink.background_geometry - where the picture of a background goes, how large it is, and how it is repeated. After
  Chromium 150's third_party/blink/renderer/core/paint/background_image_geometry.cc and
  box_background_paint_context.cc.
  Copyright (C) 2003, 2004, 2005, 2006, 2007, 2008, 2009, 2010 Apple Inc., 2006 Allan Sandfeld Jensen, 2009 Google Inc.
  and The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here:
  - A box is always in one piece, except for an inline, which gets its whole strip as a rectangle.
  - Not here: border-shape, pages of paper and SVG. }
unit blink.background_geometry;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.computed_style, blink.fill_layer, blink.layout_geometry, blink.layout_unit;

type
  { what the background of a box depends on }
  TBackgroundContext = record
    { of the element that has the background }
    Style: TComputedStyle;
    { and of the box that it is placed in: for the background of a row in a cell that is the row }
    PositioningStyle: TComputedStyle;
    Border, Padding: TPhysicalBoxStrut;
    { it covers all of the window }
    IsView: Boolean;
    { in a cell, of a part of the table around it }
    IsCellOfContainer: Boolean;
    { for these two: the size of the box that it is placed in, and where in it is what is drawn }
    PositioningSize: TPhysicalSize;
    ElementOffset: TPhysicalOffset;
    { it is drawn with the backgrounds of blocks, below everything else }
    IsBlockBackground: Boolean;
    { of the window, for background-attachment: fixed }
    HasViewport: Boolean;
    Viewport: TPhysicalRect;
    { for a whole block; other cases are set afterwards }
    class function Create(Style: TComputedStyle; const Border, Padding: TPhysicalBoxStrut): TBackgroundContext; static;
    { background-clip, which counts for less in the window }
    function EffectiveClip(const Layer: TFillLayer): TFillBox;
    { is this layer placed in the window, and not in the box? }
    function UsesFixedAttachment(const Layer: TFillLayer): Boolean;
  end;

  { snapped is what is drawn, on whole pixels; unsnapped is where it would be }
  TBackgroundGeometry = record
  private
    FPhase: TPhysicalOffset;
    { for one tile that is not repeated }
    procedure SetNoRepeatX(const Layer: TFillLayer; const X, SnappedX: TLayoutUnit);
    procedure SetNoRepeatY(const Layer: TFillLayer; const Y, SnappedY: TLayoutUnit);
    { how large one tile is, by background-size }
    procedure TakeTileSize(const Layer: TFillLayer; Style: TComputedStyle; const Area, SnappedArea: TPhysicalSize);
    { where the first one is, by background-position and background-repeat }
    procedure TakePosition(const Layer: TFillLayer; const InBackground: TPhysicalOffset;
      const Area, SnappedArea: TPhysicalSize; const BoxOffset, SnappedBoxOffset: TPhysicalOffset);
  public
    { where it is drawn, and how it is repeated there }
    Dest, SnappedDest: TPhysicalRect;
    TileSize, Spacing: TPhysicalSize;
    { finds out all of the above }
    procedure Calculate(const Layer: TFillLayer; const Context: TBackgroundContext; const PaintRect: TPhysicalRect);
    { for something in an svg: with other boxes than others have }
    procedure CalculateInSVG(const Layer: TFillLayer; Style: TComputedStyle;
      const PositioningArea, PaintingArea: TRectF);
    { where the first tile is, from the corner of SnappedDest; never more than 0 }
    function Phase: TPhysicalOffset;
  end;

implementation

uses
  blink.css_value_keywords, blink.image_resource, blink.layout_style, blink.length,
  blink.length_functions, blink.box_border_painter, skia.blend_mode;

type
  Kw = TCSSValueID;

  { how much smaller than the border box }
  TOutsetPair = record
    Snapped, Unsnapped: TPhysicalBoxStrut;
  end;

{ TBackgroundContext }

class function TBackgroundContext.Create(Style: TComputedStyle; const Border, Padding: TPhysicalBoxStrut):
  TBackgroundContext;
begin
  Result := Default(TBackgroundContext);
  Result.Style := Style;
  Result.PositioningStyle := Style;
  Result.Border := Border;
  Result.Padding := Padding;
  Result.IsBlockBackground := True;
end;

function TBackgroundContext.EffectiveClip(const Layer: TFillLayer): TFillBox;
begin
  { the window is filled up to its edges }
  if IsView then
    Result := kBorderFill
  else
    Result := Layer.Clip;
end;

function TBackgroundContext.UsesFixedAttachment(const Layer: TFillLayer): Boolean;
begin
  Result := HasViewport and not Layer.Image.IsNone and (Layer.Attachment = Kw.kFixed);
end;

{ the inner side of the border, as it is drawn }
function InnerBorderOutsets(const Context: TBackgroundContext; const Dest, Area: TPhysicalRect): TPhysicalBoxStrut;
var
  Inner: TRectF;
begin
  Inner := SnappedRoundedInnerBorder(Context.PositioningStyle, Area).Rect;
  Result.Left := LayoutUnit(Inner.X) - Dest.Left;
  Result.Top := LayoutUnit(Inner.Y) - Dest.Top;
  Result.Right := Dest.Right - LayoutUnit(Inner.Right);
  Result.Bottom := Dest.Bottom - LayoutUnit(Inner.Bottom);
end;

{ without the sides where nothing of it can be seen through the border }
function ObscuredBorderOutsets(const Context: TBackgroundContext; const Dest, Area: TPhysicalRect): TOutsetPair;
var
  Edges: TBorderEdges;
  Inner: TPhysicalBoxStrut;
begin
  Result := Default(TOutsetPair);
  Edges := BorderEdgesOf(Context.PositioningStyle);
  Inner := InnerBorderOutsets(Context, Dest, Area);
  { dashes and dots, or colors that let light through, need the background below them }
  if Edges[kTopSide].ObscuresBackground then
  begin
    Result.Snapped.Top := Inner.Top;
    Result.Unsnapped.Top := Context.Border.Top;
  end;
  if Edges[kRightSide].ObscuresBackground then
  begin
    Result.Snapped.Right := Inner.Right;
    Result.Unsnapped.Right := Context.Border.Right;
  end;
  if Edges[kBottomSide].ObscuresBackground then
  begin
    Result.Snapped.Bottom := Inner.Bottom;
    Result.Unsnapped.Bottom := Context.Border.Bottom;
  end;
  if Edges[kLeftSide].ObscuresBackground then
  begin
    Result.Snapped.Left := Inner.Left;
    Result.Unsnapped.Left := Context.Border.Left;
  end;
end;

{ how far background-clip or background-origin is within the border box }
function OutsetsOf(Box: TFillBox; IsClip, WithoutBorder: Boolean; const Context: TBackgroundContext;
  const Dest, Area: TPhysicalRect): TOutsetPair;
begin
  Result := Default(TOutsetPair);
  { content-box: without borders and paddings }
  if (Box in [kFillBoxFill, kContentFill]) and not Context.Padding.IsZero then
  begin
    Result.Unsnapped := Context.Padding + Context.Border;
    Result.Snapped := Result.Unsnapped;
  end
  { padding-box: without borders }
  else if Box in [kFillBoxFill, kContentFill, kPaddingFill] then
  begin
    Result.Unsnapped := Context.Border;
    if WithoutBorder then
      Result.Snapped := Result.Unsnapped
    else
      Result.Snapped := InnerBorderOutsets(Context, Dest, Area);
  end
  { border-box: only where the border does not hide it }
  else if IsClip and (Box in [kStrokeBoxFill, kViewBoxFill, kBorderFill]) and not WithoutBorder then
    Result := ObscuredBorderOutsets(Context, Dest, Area);
end;

function WithoutNegativeSize(const R: TPhysicalRect): TPhysicalRect;
begin
  Result := R;
  Result.Width := Result.Width.ClampNegativeToZero;
  Result.Height := Result.Height.ClampNegativeToZero;
end;

function Snapped(const R: TPhysicalRect): TPhysicalRect;
var
  Whole: TRect;
begin
  { each side on the nearest pixel }
  Whole := ToPixelSnappedRect(R);
  Result := TPhysicalRect.Create(LayoutUnit(Whole.X), LayoutUnit(Whole.Y), LayoutUnit(Whole.Width),
    LayoutUnit(Whole.Height));
end;

{ one side from the other one }
function SideForRatio(const Known, OwnRatio, KnownRatio: TLayoutUnit): TLayoutUnit;
begin
  Result := Known.MulDiv(OwnRatio, KnownRatio);
  { what has any size at all is at least one pixel }
  if (OwnRatio >= 1) and (Result < 1) then
    Result := LayoutUnit(1);
end;

{ less than 0 if there is only one tile }
function SpaceBetweenTiles(const Area, Tile: TLayoutUnit): TLayoutUnit;
var
  Count: LongInt;
begin
  { how many fit in as a whole }
  Count := (Area / Tile).ToInt;
  Result := LayoutUnit(-1);
  if Count > 1 then
    { what is left goes between them }
    Result := (Area - Count * Tile) / (Count - 1);
end;

function RoundedTileSize(const Area, Tile: TLayoutUnit): TLayoutUnit;
var
  Count: LongInt;
begin
  { as many as fit best, made a little larger or smaller }
  Count := (Area / Tile).Round;
  if Count < 1 then
    Count := 1;
  Result := Area / Count;
end;

{ how far into a tile the area begins }
function TilePhase(const Position, Extent: TLayoutUnit): TLayoutUnit;
begin
  if Extent = 0 then
    Result := LayoutUnit(0)
  else
    Result := Extent - Position mod Extent;
end;

function ResolvePosition(const Position: TLength; IsFromEnd: Boolean; const Available, Offset: TLayoutUnit):
  TLayoutUnit;
begin
  Result := MinimumValueForLength(Position, Available);
  { counted from the right or the bottom }
  if IsFromEnd then
    Result := Available - Result;
  Result := Result - Offset;
end;

{ the next mask counts outside of this one too }
function NeedsFullSize(const Layer: TFillLayer): Boolean;
begin
  Result := Layer.IsMask and Layer.HasNext and not Layer.IsPlacedOver;
end;

{ TBackgroundGeometry }

procedure TBackgroundGeometry.SetNoRepeatX(const Layer: TFillLayer; const X, SnappedX: TLayoutUnit);
begin
  { the area stays large, with only one tile in it }
  if NeedsFullSize(Layer) then
  begin
    FPhase.Left := -X;
    Spacing.Width := Dest.Width;
    Exit;
  end;
  { it begins within the area, so the area is cut to the tile }
  if X > 0 then
  begin
    Dest.Left := Dest.Left + X;
    SnappedDest.Left := LayoutUnit(Dest.Left.Round);
    Dest.Width := TileSize.Width;
    SnappedDest.Width := TileSize.Width;
    FPhase.Left := LayoutUnit(0);
  end
  else
  begin
    { it begins before the area, so only its rest can be seen }
    FPhase.Left := -X;
    Dest.Width := TileSize.Width + X;
    SnappedDest.Width := TileSize.Width + SnappedX;
  end;
  Spacing.Width := LayoutUnit(0);
end;

procedure TBackgroundGeometry.SetNoRepeatY(const Layer: TFillLayer; const Y, SnappedY: TLayoutUnit);
begin
  if NeedsFullSize(Layer) then
  begin
    FPhase.Top := -Y;
    Spacing.Height := Dest.Height;
    Exit;
  end;
  if Y > 0 then
  begin
    Dest.Top := Dest.Top + Y;
    SnappedDest.Top := LayoutUnit(Dest.Top.Round);
    Dest.Height := TileSize.Height;
    SnappedDest.Height := TileSize.Height;
    FPhase.Top := LayoutUnit(0);
  end
  else
  begin
    FPhase.Top := -Y;
    Dest.Height := TileSize.Height + Y;
    SnappedDest.Height := TileSize.Height + SnappedY;
  end;
  Spacing.Height := LayoutUnit(0);
end;

procedure TBackgroundGeometry.TakeTileSize(const Layer: TFillLayer; Style: TComputedStyle;
  const Area, SnappedArea: TPhysicalSize);
var
  Sizing: TNaturalSizing;
  Ratio, Given: TPhysicalSize;
  Whole: TSizeF;
begin
  { what the picture says of its size and shape }
  Sizing := Layer.Image.NaturalSizing(Style.EffectiveZoom);
  Ratio := TPhysicalSize.Create(TLayoutUnit.FromFloatFloor(Sizing.RatioWidth),
    TLayoutUnit.FromFloatFloor(Sizing.RatioHeight));
  { cover and contain }
  if Layer.SizeType <> kSizeLength then
  begin
    TileSize := SnappedArea;
    { without a shape it fills all of the area }
    if Ratio.IsEmpty then
      Exit;
    TileSize := SnappedArea.FitToAspectRatio(Ratio, Layer.SizeType = kSizeCover);
    { a side that does not fill the area is a whole number of pixels }
    if Layer.SizeType = kSizeContain then
    begin
      if TileSize.Width <> SnappedArea.Width then
        TileSize.Width := MaxLayoutUnit(LayoutUnit(1), LayoutUnit(TileSize.Width.Round));
      if TileSize.Height <> SnappedArea.Height then
        TileSize.Height := MaxLayoutUnit(LayoutUnit(1), LayoutUnit(TileSize.Height.Round));
    end
    else
    begin
      if TileSize.Width <> SnappedArea.Width then
        TileSize.Width := MaxLayoutUnit(LayoutUnit(1), TileSize.Width);
      if TileSize.Height <> SnappedArea.Height then
        TileSize.Height := MaxLayoutUnit(LayoutUnit(1), TileSize.Height);
    end;
    Exit;
  end;
  { a picture that has a size counts exactly, others are drawn for whole pixels }
  if Layer.Image.HasIntrinsicSize then
    Given := Area
  else
    Given := SnappedArea;
  TileSize := Given;
  { width and height as the style says them }
  if not Layer.Width.IsAuto then
    TileSize.Width := ValueForLength(Layer.Width, Given.Width);
  if not Layer.Height.IsAuto then
    TileSize.Height := ValueForLength(Layer.Height, Given.Height);
  { both are auto: as large as the picture is }
  if Layer.Width.IsAuto and Layer.Height.IsAuto then
  begin
    Whole := Layer.Image.ImageSize(Style.EffectiveZoom, TSizeF.Create(Given.Width.ToFloat, Given.Height.ToFloat));
    TileSize.Width := TLayoutUnit.FromFloatFloor(Whole.Width);
    TileSize.Height := TLayoutUnit.FromFloatFloor(Whole.Height);
  end
  { one of them is auto: it comes from the other one and the shape }
  else if Layer.Width.IsAuto then
  begin
    if not Ratio.IsEmpty then
      TileSize.Width := SideForRatio(TileSize.Height, Ratio.Width, Ratio.Height)
    else if Sizing.HasWidth then
      TileSize.Width := TLayoutUnit.FromFloatFloor(Sizing.Width);
  end
  else if Layer.Height.IsAuto then
  begin
    if not Ratio.IsEmpty then
      TileSize.Height := SideForRatio(TileSize.Width, Ratio.Height, Ratio.Width)
    else if Sizing.HasHeight then
      TileSize.Height := TLayoutUnit.FromFloatFloor(Sizing.Height);
  end;
  TileSize.Width := TileSize.Width.ClampNegativeToZero;
  TileSize.Height := TileSize.Height.ClampNegativeToZero;
end;

procedure TBackgroundGeometry.TakePosition(const Layer: TFillLayer; const InBackground: TPhysicalOffset;
  const Area, SnappedArea: TPhysicalSize; const BoxOffset, SnappedBoxOffset: TPhysicalOffset);
var
  RepeatX, RepeatY: TCSSValueID;
  Available, SnappedAvailable: TPhysicalSize;
  Before: TPhysicalSize;
  Space: TLayoutUnit;

  function X(const InWidth: TLayoutUnit): TLayoutUnit;
  begin
    Result := ResolvePosition(Layer.PositionX, Layer.IsFromRight, InWidth, InBackground.Left);
  end;

  function Y(const InHeight: TLayoutUnit): TLayoutUnit;
  begin
    Result := ResolvePosition(Layer.PositionY, Layer.IsFromBottom, InHeight, InBackground.Top);
  end;

begin
  { percentages are of the room that is left beside one tile }
  RepeatX := Layer.RepeatX;
  RepeatY := Layer.RepeatY;
  { as large as it was before it is rounded }
  Available := TPhysicalSize.Create(Area.Width - TileSize.Width, Area.Height - TileSize.Height);
  SnappedAvailable := TPhysicalSize.Create(SnappedArea.Width - TileSize.Width, SnappedArea.Height - TileSize.Height);
  { round: tiles change their size until they fit in exactly }
  if (RepeatX = Kw.kRound) and (SnappedArea.Width > 0) and (TileSize.Width > 0) then
  begin
    Before := TileSize;
    TileSize.Width := RoundedTileSize(SnappedArea.Width, Before.Width);
    { the other side keeps the shape of the picture }
    if Layer.Height.IsAuto and (RepeatY <> Kw.kRound) then
      TileSize.Height := SideForRatio(TileSize.Width, Before.Height, Before.Width);
    FPhase.Left := TilePhase(X(SnappedAvailable.Width) + BoxOffset.Left, TileSize.Width);
    Spacing := Default(TPhysicalSize);
  end;
  if (RepeatY = Kw.kRound) and (SnappedArea.Height > 0) and (TileSize.Height > 0) then
  begin
    Before := TileSize;
    TileSize.Height := RoundedTileSize(SnappedArea.Height, Before.Height);
    if Layer.Width.IsAuto and (RepeatX <> Kw.kRound) then
      TileSize.Width := SideForRatio(TileSize.Height, Before.Width, Before.Height);
    FPhase.Top := TilePhase(Y(SnappedAvailable.Height) + BoxOffset.Top, TileSize.Height);
    Spacing := Default(TPhysicalSize);
  end;

  { repeat: only where the first one begins matters }
  if RepeatX = Kw.kRepeat then
  begin
    FPhase.Left := TilePhase(BoxOffset.Left + X(Available.Width), TileSize.Width);
    Spacing.Width := LayoutUnit(0);
  end
  { space: whole tiles, with gaps between them }
  else if (RepeatX = Kw.kSpace) and (TileSize.Width > 0) then
  begin
    Space := SpaceBetweenTiles(SnappedArea.Width, TileSize.Width);
    if Space >= 0 then
    begin
      Spacing.Width := Space;
      FPhase.Left := TilePhase(SnappedBoxOffset.Left, TileSize.Width + Space);
    end
    { only one fits in, so it is as if there were no repeat }
    else
      RepeatX := Kw.kNoRepeat;
  end;
  if RepeatX = Kw.kNoRepeat then
    SetNoRepeatX(Layer, BoxOffset.Left + X(Available.Width), SnappedBoxOffset.Left + X(SnappedAvailable.Width));

  { the same from top to bottom }
  if RepeatY = Kw.kRepeat then
  begin
    FPhase.Top := TilePhase(BoxOffset.Top + Y(Available.Height), TileSize.Height);
    Spacing.Height := LayoutUnit(0);
  end
  else if (RepeatY = Kw.kSpace) and (TileSize.Height > 0) then
  begin
    Space := SpaceBetweenTiles(SnappedArea.Height, TileSize.Height);
    if Space >= 0 then
    begin
      Spacing.Height := Space;
      FPhase.Top := TilePhase(SnappedBoxOffset.Top, TileSize.Height + Space);
    end
    else
      RepeatY := Kw.kNoRepeat;
  end;
  if RepeatY = Kw.kNoRepeat then
    SetNoRepeatY(Layer, BoxOffset.Top + Y(Available.Height), SnappedBoxOffset.Top + Y(SnappedAvailable.Height));
end;

procedure TBackgroundGeometry.Calculate(const Layer: TFillLayer; const Context: TBackgroundContext;
  const PaintRect: TPhysicalRect);
var
  Area, SnappedArea: TPhysicalRect;
  BoxOffset, SnappedBoxOffset, InBackground: TPhysicalOffset;
  DestOutsets, AreaOutsets: TOutsetPair;
  IsFixed, WithoutBorder: Boolean;
begin
  FPhase := Default(TPhysicalOffset);
  TileSize := Default(TPhysicalSize);
  Spacing := Default(TPhysicalSize);
  BoxOffset := Default(TPhysicalOffset);
  SnappedBoxOffset := Default(TPhysicalOffset);
  IsFixed := Context.UsesFixedAttachment(Layer);
  { fixed: all is relative to the window }
  if IsFixed then
  begin
    Area := Context.Viewport;
    SnappedArea := Area;
    Dest := Area;
    SnappedDest := Area;
    InBackground := Default(TPhysicalOffset);
  end
  else
  begin
    { for these the box that it is placed in is not the one that is drawn }
    if Context.IsView or Context.IsCellOfContainer then
      Area := TPhysicalRect.Create(Default(TPhysicalOffset), Context.PositioningSize)
    else
      Area := PaintRect;
    Dest := PaintRect;
    { all cases in which the border does not hide the background }
    WithoutBorder := not Context.IsBlockBackground or Layer.IsMask or not Layer.IsPlacedOver or Context.IsView
      or Context.IsCellOfContainer or not IsWordValue(Context.PositioningStyle.BorderImageSource, Kw.kNone)
      or (Context.PositioningStyle.BorderCollapse = Kw.kCollapse);
    { where it is drawn, by background-clip }
    DestOutsets := OutsetsOf(Context.EffectiveClip(Layer), True, WithoutBorder, Context, Dest, Area);
    { where it is placed, by background-origin }
    AreaOutsets := OutsetsOf(Layer.Origin, False, WithoutBorder, Context, Area, Area);
    BoxOffset := AreaOutsets.Unsnapped.Offset - DestOutsets.Unsnapped.Offset;
    SnappedBoxOffset := AreaOutsets.Snapped.Offset - DestOutsets.Snapped.Offset;
    SnappedDest := Dest;
    SnappedDest.Contract(DestOutsets.Snapped);
    SnappedDest := WithoutNegativeSize(Snapped(SnappedDest));
    { the same once more without rounding }
    Dest.Contract(DestOutsets.Unsnapped);
    Dest := WithoutNegativeSize(Dest);
    SnappedArea := Area;
    SnappedArea.Contract(AreaOutsets.Snapped);
    SnappedArea := WithoutNegativeSize(Snapped(SnappedArea));
    Area.Contract(AreaOutsets.Unsnapped);
    Area := WithoutNegativeSize(Area);
    InBackground := Context.ElementOffset;
  end;
  TakeTileSize(Layer, Context.Style, Area.Size, SnappedArea.Size);
  TakePosition(Layer, InBackground, Area.Size, SnappedArea.Size, BoxOffset, SnappedBoxOffset);
  { only the part of the window that the box covers is drawn }
  if IsFixed then
  begin
    FPhase.Left := FPhase.Left + (PaintRect.Left - Dest.Left).ClampNegativeToZero;
    FPhase.Top := FPhase.Top + (PaintRect.Top - Dest.Top).ClampNegativeToZero;
  end;
  { never outside of the box }
  if Layer.Clip <> kNoClipFill then
  begin
    Dest.Intersect(PaintRect);
    SnappedDest.Intersect(PaintRect);
  end;
  SnappedDest := Snapped(SnappedDest);
end;

procedure TBackgroundGeometry.CalculateInSVG(const Layer: TFillLayer; Style: TComputedStyle; const PositioningArea,
  PaintingArea: TRectF);
var
  Area: TPhysicalRect;
  BoxOffset: TPhysicalOffset;
begin
  FPhase := Default(TPhysicalOffset);
  TileSize := Default(TPhysicalSize);
  Spacing := Default(TPhysicalSize);
  { there is nothing to be rounded, as an svg has a scale of its own }
  Area := TPhysicalRect.EnclosingRect(PositioningArea);
  Dest := TPhysicalRect.EnclosingRect(PaintingArea);
  BoxOffset := Area.Offset - Dest.Offset;
  SnappedDest := Dest;
  TakeTileSize(Layer, Style, Area.Size, Area.Size);
  TakePosition(Layer, Default(TPhysicalOffset), Area.Size, Area.Size, BoxOffset, BoxOffset);
end;

function TBackgroundGeometry.Phase: TPhysicalOffset;
begin
  { the first tile begins at the corner of the area or before it }
  Result.Left := -FPhase.Left mod (TileSize.Width + Spacing.Width);
  Result.Top := -FPhase.Top mod (TileSize.Height + Spacing.Height);
end;

end.
