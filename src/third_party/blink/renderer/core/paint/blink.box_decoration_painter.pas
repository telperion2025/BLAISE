{ blink.box_decoration_painter - shadows, backgrounds and borders of whole boxes, of the parts of tables, of fieldsets
  and of inline boxes. After Chromium 150's core/paint/box_fragment_painter.cc, box_decoration_data.h,
  table_painters.cc, fieldset_painter.cc, fieldset_paint_info.cc and inline_box_fragment_painter.cc. Copyright The
  Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here:
  - boxes are in one piece, never spread over several pages or columns;
  - a row or a column whose background is clipped to text gets none. }
unit blink.box_decoration_painter;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, blink.color, blink.computed_style, blink.background_geometry, blink.box_border_painter,
  blink.box_painter, blink.fill_layer, blink.image_resource, blink.layout_geometry, blink.layout_object,
  blink.layout_result, blink.layout_unit, blink.nine_piece_image_painter, blink.table_types, cc.paint_op_buffer;

type
  { an inline box in one of its lines }
  TInlinePiece = record
    Style: TComputedStyle;
    { of the box, for how its background is placed }
    Border, Padding: TPhysicalBoxStrut;
    Rect: TPhysicalRect;
    Sides: TBoxSides;
    { it has others. Then they are one long strip, and this is where that is }
    HasOthers: Boolean;
    Strip: TPhysicalRect;
    { the same for border-image, which goes from left to right also if the text doesn't }
    BorderStrip: TPhysicalRect;
  end;

  TBoxDecorationPainter = class
  private
    FImages: TImageLoader;
    function ClipsCell(Cell: TPhysicalBoxFragment): Boolean;
    procedure PaintBox(Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
    procedure PaintTable(Table: TPhysicalBoxFragment; const Rect: TPhysicalRect);
    procedure PaintColumns(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure PaintTablePart(Part: TPhysicalBoxFragment; const Rect: TPhysicalRect);
    procedure PaintIntoCells(Row: TPhysicalBoxFragment; const RowOffset: TPhysicalOffset; Part: TLayoutObject;
      const PartRect: TPhysicalRect);
    procedure PaintIntoCell(Cell: TPhysicalBoxFragment; const Offset: TPhysicalOffset; Part: TLayoutObject;
      const PartRect: TPhysicalRect);
    procedure PaintPieceLayers(var Background: TBoxBackground; const Piece: TInlinePiece);
    procedure PaintPieceImage(const Image: TNinePieceImage; const Piece: TInlinePiece);
    procedure PaintFieldset(Fieldset: TPhysicalBoxFragment; const Rect: TPhysicalRect);
    function BleedOf(Style: TComputedStyle; const Layers: TFillLayers; HasBorder, IsAlwaysClipped: Boolean):
      TBleedAvoidance;
    function ContextOf(Fragment: TPhysicalBoxFragment): TBackgroundContext;
  public
    { where all is drawn }
    Context: TPaintRecorder;
    { of what is drawn next: the window, for background-attachment: fixed, and its letters }
    HasViewport: Boolean;
    Viewport: TPhysicalRect;
    OnPaintText: TPaintTextMask;
    OnPaintSVGMask: TPaintSVGMask;
    { of a box with something to scroll: its background is drawn with what moves, or all but that }
    IsInContents, SkipsBackground: Boolean;
    constructor Create(Images: TImageLoader);
    { does the background of a box move with what can be scrolled in it, or may it do both? }
    procedure LocateBackground(Fragment: TPhysicalBoxFragment; out InBorderBox, InContents: Boolean);
    { is there anything? }
    function NeedsPaint(Fragment: TPhysicalBoxFragment): Boolean;
    procedure Paint(Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
    procedure PaintInline(const Piece: TInlinePiece);
    { what their masks leave }
    procedure PaintMask(Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
    procedure PaintInlineMask(const Piece: TInlinePiece; AnObject: TLayoutObject);
    { the borders that the cells of a table share. Offset is that of the table }
    procedure PaintCollapsedBorders(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    function LayersOf(Style: TComputedStyle): TFillLayers;
  end;

function BackgroundColorOf(Style: TComputedStyle): TColor;
{ what belongs to a box is drawn within this, shadows and all }
function BoxVisualRect(const Rect: TPhysicalRect; Style: TComputedStyle): TRect;
function SidesOf(Fragment: TPhysicalBoxFragment): TBoxSides;

implementation

uses
  blink.svg_layout, blink.css_value_keywords, blink.graphics_context, blink.layout_style, blink.length_utils,
  blink.outline_painter, blink.paint_layer, blink.scrollable_overflow, blink.shadow, blink.style_color,
  blink.table_borders, blink.theme_painter, blink.writing_mode;

type
  Kw = TCSSValueID;

function BackgroundColorOf(Style: TComputedStyle): TColor;
begin
  Result := ResolveColor(Style.BackgroundColor, Style.CurrentColor);
end;

function HasShadow(Style: TComputedStyle): Boolean;
begin
  Result := (Style.BoxShadow <> nil) and not IsWordValue(Style.BoxShadow, Kw.kNone);
end;

function BoxVisualRect(const Rect: TPhysicalRect; Style: TComputedStyle): TRect;
var
  R: TRectF;
  Around, WithOutline: TPhysicalRect;
begin
  Around := Rect;
  Around.Expand(BorderImageOutsets(Style));
  if Style.HasOutline then
  begin
    WithOutline := Rect;
    WithOutline.Inflate(LayoutUnit(OutlineExtent(Style)));
    Around.UniteEvenIfEmpty(WithOutline);
  end;
  Result := ToEnclosingRect(Around);
  if not HasShadow(Style) then
    Exit;
  R := Rect.ToRectF;
  R.Outset(BoxShadowOutsets(Style));
  Result.UnionEvenIfEmpty(gfx.geometry.ToEnclosingRect(R));
end;

function SidesOf(Fragment: TPhysicalBoxFragment): TBoxSides;
begin
  Result := [];
  if Fragment.IncludeTop then
    Include(Result, kTopSide);
  if Fragment.IncludeRight then
    Include(Result, kRightSide);
  if Fragment.IncludeBottom then
    Include(Result, kBottomSide);
  if Fragment.IncludeLeft then
    Include(Result, kLeftSide);
end;

{ TBoxDecorationPainter }

constructor TBoxDecorationPainter.Create(Images: TImageLoader);
begin
  inherited Create;
  FImages := Images;
end;

function TBoxDecorationPainter.LayersOf(Style: TComputedStyle): TFillLayers;
begin
  Result := BackgroundLayersOf(Style, FImages);
end;

procedure TBoxDecorationPainter.LocateBackground(Fragment: TPhysicalBoxFragment;
  out InBorderBox, InContents: Boolean);
var
  Style: TComputedStyle;
  Layers: TFillLayers;
  Color: TColor;
  I: LongInt;
  Shadows: TShadows;
  IsBoth, IsView: Boolean;

  { the borders let nothing through }
  function BordersCover: Boolean;
  var
    Edges: TBorderEdges;
    Side: TBoxSide;
  begin
    Result := True;
    Edges := BorderEdgesOf(Style);
    for Side := Low(TBoxSide) to High(TBoxSide) do
      if (Edges[Side].UsedWidth <> 0)
        and not (Edges[Side].Color.IsOpaque and (Edges[Side].Style = kSolidBorder)) then
        Result := False;
  end;

begin
  InBorderBox := True;
  InContents := False;
  Style := Fragment.Style;
  IsView := Fragment.LayoutObject is TLayoutView;
  if not IsView and not ScrollsOverflow(Fragment) or not IsWordValue(Style.BorderImageSource, Kw.kNone) then
    Exit;
  Shadows := ShadowsOf(Style.BoxShadow, Style);
  for I := 0 to High(Shadows) do
    if Shadows[I].IsInset then
      Exit;
  Layers := LayersOf(Style);
  Color := BackgroundColorOf(Style);
  IsBoth := False;
  for I := 0 to High(Layers) do
  begin
    { the background of the page moves with it if it is not fixed }
    if (Layers[I].Attachment = Kw.kLocal) or IsView and (Layers[I].Attachment <> Kw.kFixed) then
      Continue;
    if not Layers[I].Image.IsNone or Layers[I].HasNext or Color.IsFullyTransparent then
      Exit;
    case Layers[I].Clip of
      kPaddingFill: ;
      kBorderFill:
        if not BordersCover then
          if Color.IsOpaque then
            IsBoth := True
          else
            Exit;
      kContentFill:
        if not Fragment.Padding.IsZero then
          Exit;
    else
      Exit;
    end;
  end;
  if (Fragment.LayoutObject.Parent <> nil) and Preserves3d(Fragment.LayoutObject.Parent.Style)
    and not Preserves3d(Style) then
    Exit;
  InBorderBox := IsBoth;
  InContents := True;
end;

function TBoxDecorationPainter.NeedsPaint(Fragment: TPhysicalBoxFragment): Boolean;
var
  Style: TComputedStyle;
begin
  Style := Fragment.Style;
  if IsInContents then
    Exit(Style.HasBackground or HasAppearance(Style));
  Result := Style.HasBackground or Style.HasBorderDecoration and not Fragment.HasCollapsedBorders or HasShadow(Style)
    or HasAppearance(Style)
    or Fragment.IsTable and (TTableFragmentData(Fragment.TableData).ColumnGeometries <> nil);
end;

function TBoxDecorationPainter.BleedOf(Style: TComputedStyle; const Layers: TFillLayers;
  HasBorder, IsAlwaysClipped: Boolean): TBleedAvoidance;
begin
  if HasBorder and TNinePieceImage.BorderOf(Style, FImages).CanRender then
  begin
    if HasBorderRadius(Style) or not BorderImageOutsets(Style).IsZero then
      Exit(kBleedNone);
    HasBorder := False;
  end;
  Result := BleedAvoidanceFor(Style, Layers, BackgroundColorOf(Style), HasBorder, IsAlwaysClipped);
end;

function TBoxDecorationPainter.ContextOf(Fragment: TPhysicalBoxFragment): TBackgroundContext;
begin
  Result := TBackgroundContext.Create(Fragment.Style, Fragment.Border, Fragment.Padding);
  Result.HasViewport := HasViewport;
  Result.Viewport := Viewport;
end;

procedure TBoxDecorationPainter.Paint(Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Box: TLayoutObject;
  R: TPhysicalRect;
begin
  Box := Fragment.LayoutObject;
  if Fragment.IsFieldsetContainer then
    PaintFieldset(Fragment, Rect)
  else if not Fragment.IsTablePart then
    PaintBox(Fragment, Rect)
  else if Box.IsTableCell then
  begin
    if not ClipsCell(Fragment) then
      PaintBox(Fragment, Rect)
    else
    begin
      R := Rect;
      R.Contract(Fragment.Border);
      Context.Save;
      Context.Clip(ToPixelSnappedRect(R));
      PaintBox(Fragment, Rect);
      Context.Restore;
    end;
  end
  else if Fragment.IsTable then
    PaintTable(Fragment, Rect)
  else
    PaintTablePart(Fragment, Rect);
end;

procedure TBoxDecorationPainter.PaintBox(Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Style: TComputedStyle;
  Box: TLayoutObject;
  HasBackground, HasBorder, HasTheme, IsShaded: Boolean;
  Background: TBoxBackground;
  Bleed: TBleedAvoidance;
  Layers: TFillLayers;
  Sides: TBoxSides;
  Inner, Area: TPhysicalRect;
begin
  Style := Fragment.Style;
  Box := Fragment.LayoutObject;
  Sides := SidesOf(Fragment);
  HasBackground := Style.HasBackground and not Box.IsDocumentElement and (Box <> Box.View.BackgroundSource)
    and not SkipsBackground;
  HasBorder := Style.HasBorderDecoration and not Fragment.HasCollapsedBorders and not IsInContents;
  IsShaded := HasShadow(Style) and not IsInContents;
  if IsShaded then
    PaintNormalBoxShadow(Context, Rect, Style, Sides, not HasBackground);
  Bleed := kBleedNone;
  Layers := nil;
  if HasBackground then
  begin
    Layers := LayersOf(Style);
    if not IsInContents then
      Bleed := BleedOf(Style, Layers, HasBorder, Box is TLayoutImage);
  end;
  if BleedAvoidanceIsClipping(Bleed) then
  begin
    Context.Save;
    Context.ClipRounded(SnappedRoundedBorder(Style, Rect, Sides));
    if Bleed = kBleedClipLayer then
      Context.BeginLayer(Single(1));
  end;
  HasTheme := HasAppearance(Style) and PaintTheme(Context, Fragment, Rect);
  if HasBackground and not HasTheme then
  begin
    Background := TBoxBackground.Create(Context, Style, ContextOf(Fragment));
    Background.Layers := Layers;
    Background.Color := BackgroundColorOf(Style);
    Background.Bleed := Bleed;
    Background.Sides := Sides;
    Background.IsScrollContainer := (Box is TLayoutBox) and TLayoutBox(Box).IsScrollContainer;
    Background.IsInContents := IsInContents;
    if Background.IsScrollContainer and not IsInContents then
    begin
      Area := ScrolledAreaOf(Fragment);
      Background.ScrolledRect.Offset := Rect.Offset;
      { what starts at its right end begins further to the left }
      Background.ScrolledRect.Left := Rect.Left + LayoutUnit((Area.Left - Fragment.Border.Left).Ceil);
      Background.ScrolledRect.Top := Rect.Top + LayoutUnit((Area.Top - Fragment.Border.Top).Ceil);
      Background.ScrolledRect.Width := Area.Width + LayoutUnit(Fragment.Border.Left.ToInt)
        + LayoutUnit(Fragment.Border.Right.ToInt);
      Background.ScrolledRect.Height := Area.Height + LayoutUnit(Fragment.Border.Top.ToInt)
        + LayoutUnit(Fragment.Border.Bottom.ToInt);
    end;
    Background.OnPaintText := OnPaintText;
    Background.Paint(Rect);
  end;
  if HasAppearance(Style) and not HasTheme then
    PaintThemeDecorations(Context, Fragment, Rect);
  if IsShaded then
    if Box.IsTableCell then
    begin
      Inner := Rect;
      Inner.Contract(Fragment.Border);
      PaintInsetBoxShadowWithin(Context, Inner, Style);
    end
    else
      PaintInsetBoxShadow(Context, Rect, Style, Sides);
  if HasBorder and not HasTheme and not ThemeReplacesBorder(Style) then
    PaintBorderOrImage(Context, Rect, Style, FImages, Bleed, Sides);
  if Bleed = kBleedClipLayer then
    Context.EndLayer;
  if BleedAvoidanceIsClipping(Bleed) then
    Context.Restore;
end;

{ --- inline boxes }

{ the border goes through the middle of the legend. CutOut: where the legend is instead of it }
function FieldsetOutsets(Fieldset: TPhysicalBoxFragment; out CutOut: TPhysicalRect): TPhysicalBoxStrut;
var
  Style: TComputedStyle;
  Legend: TPhysicalRect;
  Mode: TWritingDirectionMode;
  Outsets: TPhysicalBoxStrut;
  Relative, Offset: TLogicalOffset;
  Size: TPhysicalSize;
  LegendSize, BorderSize, Excess: TLayoutUnit;
  Converter: TWritingModeConverter;
begin
  Style := Fieldset.Style;
  Mode := Style.GetWritingDirection;
  Legend := Default(TPhysicalRect);
  if (Fieldset.Children <> nil) and Fieldset.Children[0].Fragment.IsBox
    and (TPhysicalBoxFragment(Fieldset.Children[0].Fragment).BoxType = TBoxType.kRenderedLegend) then
  begin
    { where it is without position: relative }
    Legend.Size := Fieldset.Children[0].Fragment.Size;
    Size := TPhysicalSize.Create(
      Fieldset.Size.Width - Fieldset.Border.HorizontalSum - Fieldset.Padding.HorizontalSum,
      Fieldset.Size.Height - Fieldset.Border.VerticalSum - Fieldset.Padding.VerticalSum);
    Relative := ComputeRelativeOffset(Fieldset.Children[0].Fragment.Style, Mode,
      ToLogicalSize(Size, Mode.WritingMode));
    Converter := TWritingModeConverter.Create(Mode, Fieldset.Size);
    Offset := Converter.ToLogical(Fieldset.Children[0].Offset, Legend.Size);
    Offset.InlineOffset := Offset.InlineOffset - Relative.InlineOffset;
    Offset.BlockOffset := Offset.BlockOffset - Relative.BlockOffset;
    Legend.Offset := Converter.ToPhysical(Offset, Legend.Size);
  end;
  Outsets := Default(TPhysicalBoxStrut);
  if Style.IsHorizontalWritingMode then
  begin
    LegendSize := Legend.Height;
    BorderSize := Fieldset.Border.Top;
    Excess := LegendSize - BorderSize;
    if Excess > 0 then
      Outsets.Top := Excess / 2;
    if BorderSize > LegendSize then
      LegendSize := BorderSize;
    CutOut := TPhysicalRect.Create(Legend.Left, LayoutUnit(0), Legend.Width, LegendSize);
  end
  else
  begin
    LegendSize := Legend.Width;
    if Mode.IsFlippedBlocks then
      BorderSize := Fieldset.Border.Right
    else
      BorderSize := Fieldset.Border.Left;
    Excess := LegendSize - BorderSize;
    if Excess > 0 then
      if Mode.IsFlippedBlocks then
        Outsets.Right := Excess / 2
      else
        Outsets.Left := Excess / 2;
    if BorderSize > LegendSize then
      LegendSize := BorderSize;
    CutOut := TPhysicalRect.Create(LayoutUnit(0), Legend.Top, LegendSize, Legend.Height);
    if Mode.IsFlippedBlocks then
      CutOut.Left := Fieldset.Size.Width - LegendSize;
  end;
  Result := Outsets;
end;

procedure TBoxDecorationPainter.PaintPieceLayers(var Background: TBoxBackground; const Piece: TInlinePiece);
var
  I: LongInt;

  procedure PaintOne(const Rect: TPhysicalRect);
  begin
    if Background.Layers[I].IsMask then
      Background.PaintMaskLayer(Background.Layers[I], Rect)
    else
      Background.PaintLayer(Background.Layers[I], Rect);
  end;

begin
  for I := High(Background.Layers) downto 0 do
    if Piece.HasOthers and (Background.Layers[I].Image.CanRender or HasBorderRadius(Piece.Style)) then
    begin
      Context.Save;
      Context.Clip(ToPixelSnappedRect(Piece.Rect));
      Background.HasMultipleBoxes := True;
      PaintOne(Piece.Strip);
      Context.Restore;
    end
    else
    begin
      Background.HasMultipleBoxes := False;
      PaintOne(Piece.Rect);
    end;
end;

{ if it has others, then a part of what goes around the whole strip }
procedure TBoxDecorationPainter.PaintPieceImage(const Image: TNinePieceImage; const Piece: TInlinePiece);
var
  Outsets: TPhysicalBoxStrut;
  R: TPhysicalRect;
begin
  if not Piece.HasOthers then
  begin
    Image.Paint(Context, Piece.Rect, Piece.Sides);
    Exit;
  end;
  Outsets := Image.Outsets;
  if not (kTopSide in Piece.Sides) then
    Outsets.Top := LayoutUnit(0);
  if not (kRightSide in Piece.Sides) then
    Outsets.Right := LayoutUnit(0);
  if not (kBottomSide in Piece.Sides) then
    Outsets.Bottom := LayoutUnit(0);
  if not (kLeftSide in Piece.Sides) then
    Outsets.Left := LayoutUnit(0);
  R := Piece.Rect;
  R.Expand(Outsets);
  Context.Save;
  Context.Clip(ToPixelSnappedRect(R));
  Image.Paint(Context, Piece.BorderStrip);
  Context.Restore;
end;

procedure TBoxDecorationPainter.PaintMask(Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Background: TBoxBackground;
  Place, CutOut: TPhysicalRect;
  Image: TNinePieceImage;
begin
  Place := Rect;
  if Fragment.IsFieldsetContainer then
    Place.Contract(FieldsetOutsets(Fragment, CutOut));
  Background := TBoxBackground.Create(Context, Fragment.Style, ContextOf(Fragment));
  Background.Layers := MaskLayersFor(Fragment.LayoutObject, FImages);
  Background.OnPaintSVGMask := OnPaintSVGMask;
  Background.Paint(Place);
  Image := TNinePieceImage.MaskOf(Fragment.Style, FImages);
  if Image.CanRender then
    Image.Paint(Context, Place, SidesOf(Fragment));
end;

procedure TBoxDecorationPainter.PaintInlineMask(const Piece: TInlinePiece; AnObject: TLayoutObject);
var
  Background: TBoxBackground;
  Image: TNinePieceImage;
begin
  Background := TBoxBackground.Create(Context, Piece.Style,
    TBackgroundContext.Create(Piece.Style, Piece.Border, Piece.Padding));
  Background.Geometry.IsBlockBackground := False;
  Background.Layers := MaskLayersFor(AnObject, FImages);
  Background.OnPaintSVGMask := OnPaintSVGMask;
  Background.PieceSize := Piece.Rect.Size;
  PaintPieceLayers(Background, Piece);
  Image := TNinePieceImage.MaskOf(Piece.Style, FImages);
  if Image.CanRender then
    PaintPieceImage(Image, Piece);
end;

procedure TBoxDecorationPainter.PaintInline(const Piece: TInlinePiece);
var
  Background: TBoxBackground;
  Image: TNinePieceImage;
begin
  if HasShadow(Piece.Style) then
    PaintNormalBoxShadow(Context, Piece.Rect, Piece.Style, Piece.Sides);
  Background := TBoxBackground.Create(Context, Piece.Style,
    TBackgroundContext.Create(Piece.Style, Piece.Border, Piece.Padding));
  Background.Geometry.IsBlockBackground := False;
  Background.Geometry.HasViewport := HasViewport;
  Background.Geometry.Viewport := Viewport;
  Background.Layers := LayersOf(Piece.Style);
  Background.Color := BackgroundColorOf(Piece.Style);
  Background.OnPaintText := OnPaintText;
  Background.PieceSize := Piece.Rect.Size;
  PaintPieceLayers(Background, Piece);
  if HasShadow(Piece.Style) then
    PaintInsetBoxShadow(Context, Piece.Rect, Piece.Style, Piece.Sides);
  if not Piece.Style.HasBorderDecoration then
    Exit;
  Image := TNinePieceImage.BorderOf(Piece.Style, FImages);
  if Image.CanRender then
    PaintPieceImage(Image, Piece)
  else
    PaintBorderOrImage(Context, Piece.Rect, Piece.Style, FImages, kBleedNone, Piece.Sides);
end;

{ --- fieldsets }

procedure TBoxDecorationPainter.PaintFieldset(Fieldset: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Style: TComputedStyle;
  CutOut, Rest: TPhysicalRect;
  Outsets: TPhysicalBoxStrut;
  Background: TBoxBackground;
  Layers: TFillLayers;
  Bleed: TBleedAvoidance;
begin
  Style := Fieldset.Style;
  Outsets := FieldsetOutsets(Fieldset, CutOut);
  Rest := Rect;
  Rest.Contract(Outsets);
  if HasShadow(Style) then
    PaintNormalBoxShadow(Context, Rest, Style);
  Layers := LayersOf(Style);
  Bleed := BleedOf(Style, Layers, Style.HasBorderDecoration, False);
  Context.Save;
  if BleedAvoidanceIsClipping(Bleed) then
  begin
    Context.ClipRounded(SnappedRoundedBorder(Style, Rest));
    if Bleed = kBleedClipLayer then
      Context.BeginLayer(Single(1));
  end;
  if Style.HasBackground then
  begin
    Background := TBoxBackground.Create(Context, Style, ContextOf(Fieldset));
    Background.Layers := Layers;
    Background.Color := BackgroundColorOf(Style);
    Background.OnPaintText := OnPaintText;
    Background.Paint(Rest);
  end;
  if HasShadow(Style) then
    PaintInsetBoxShadow(Context, Rest, Style);
  if Style.HasBorderDecoration then
  begin
    CutOut := CutOut + Rect.Offset;
    Context.ClipOut(TRectF.Create(ToPixelSnappedRect(CutOut)));
    PaintBorderOrImage(Context, Rest, Style, FImages, Bleed);
  end;
  if Bleed = kBleedClipLayer then
    Context.EndLayer;
  Context.Restore;
end;

{ --- tables }

{ one that is not drawn together with the table must not cover its borders }
function TBoxDecorationPainter.ClipsCell(Cell: TPhysicalBoxFragment): Boolean;

  function HasLayer(Box: TLayoutObject): Boolean;
  begin
    Result := (Box <> nil) and (Box.HasNonVisibleOverflow or (PaintOf(Box) <> nil) and (PaintOf(Box).Layer <> nil));
  end;

begin
  Result := Cell.HasCollapsedBorders and (HasLayer(Cell.LayoutObject) or HasLayer(Cell.LayoutObject.Parent)
    or HasLayer(Cell.LayoutObject.Parent.Parent));
end;

procedure TBoxDecorationPainter.PaintTable(Table: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Grid: TPhysicalRect;
  Data: TTableFragmentData;
  I: LongInt;
begin
  Data := TTableFragmentData(Table.TableData);
  Grid := TWritingModeConverter.Create(Table.Style.GetWritingDirection, Table.Size).ToPhysical(Data.GridRect)
    + Rect.Offset;
  PaintBox(Table, Grid);
  for I := 0 to High(Data.ColumnGeometries) do
    if Data.ColumnGeometries[I].Column.HasBoxDecorationBackground then
    begin
      PaintColumns(Table, Rect.Offset);
      Exit;
    end;
end;

{ columns are only seen through the cells in them }
procedure TBoxDecorationPainter.PaintColumns(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Data: TTableFragmentData;
  Converter: TWritingModeConverter;
  Columns: TLogicalRect;
  All: TPhysicalRect;
  IsFirst: Boolean;
  I, J, K, N, Index: LongInt;
  Section, Row, Cell: TPhysicalBoxFragment;
  Size: TLogicalSize;
  Part: TPhysicalRect;
  Geometry: TTableColumnGeometry;
begin
  Data := TTableFragmentData(Table.TableData);
  Converter := TWritingModeConverter.Create(Table.Style.GetWritingDirection, Table.Size);
  Columns := Default(TLogicalRect);
  IsFirst := True;
  for I := 0 to High(Table.Children) do
    if Table.Children[I].Fragment.LayoutObject.IsTableSection then
      if IsFirst then
      begin
        Columns := Converter.ToLogical(TPhysicalRect.Create(Table.Children[I].Offset,
          Table.Children[I].Fragment.Size));
        IsFirst := False;
      end
      else
        Columns.UniteEvenIfEmpty(Converter.ToLogical(TPhysicalRect.Create(Table.Children[I].Offset,
          Table.Children[I].Fragment.Size)));
  All := Converter.ToPhysical(Columns) + Offset;
  Converter := TWritingModeConverter.Create(Table.Style.GetWritingDirection, All.Size);
  for I := 0 to High(Table.Children) do
  begin
    if not Table.Children[I].Fragment.LayoutObject.IsTableSection then
      Continue;
    Section := TPhysicalBoxFragment(Table.Children[I].Fragment);
    for J := 0 to High(Section.Children) do
    begin
      if not Section.Children[J].Fragment.LayoutObject.IsTableRow then
        Continue;
      Row := TPhysicalBoxFragment(Section.Children[J].Fragment);
      for K := 0 to High(Row.Children) do
      begin
        if not Row.Children[K].Fragment.LayoutObject.IsTableCell then
          Continue;
        Cell := TPhysicalBoxFragment(Row.Children[K].Fragment);
        Index := Cell.TableCellColumnIndex;
        for N := 0 to High(Data.ColumnGeometries) do
        begin
          Geometry := Data.ColumnGeometries[N];
          if not Geometry.Column.HasBoxDecorationBackground or (Index < Geometry.StartColumn)
            or (Index >= Geometry.StartColumn + Geometry.Span) then
            Continue;
          Size := Converter.ToLogical(All.Size);
          Size.InlineSize := Geometry.InlineSize;
          Part.Size := Converter.ToPhysical(Size);
          Part.Offset := All.Offset + Converter.ToPhysical(TLogicalOffset.Create(Geometry.InlineOffset,
            LayoutUnit(0)), Part.Size);
          PaintIntoCell(Cell, Offset + Table.Children[I].Offset + Section.Children[J].Offset + Row.Children[K].Offset,
            Geometry.Column, Part);
        end;
      end;
    end;
  end;
end;

{ sections and rows are only seen through their cells too }
procedure TBoxDecorationPainter.PaintTablePart(Part: TPhysicalBoxFragment; const Rect: TPhysicalRect);
var
  Style: TComputedStyle;
  I: LongInt;
begin
  Style := Part.Style;
  if HasShadow(Style) then
    PaintNormalBoxShadow(Context, Rect, Style, kAllSides, not Style.HasBackground);
  if Part.LayoutObject.IsTableRow then
    PaintIntoCells(Part, Rect.Offset, Part.LayoutObject, Rect)
  else
    for I := 0 to High(Part.Children) do
      if Part.Children[I].Fragment.LayoutObject.IsTableRow then
        PaintIntoCells(TPhysicalBoxFragment(Part.Children[I].Fragment), Rect.Offset + Part.Children[I].Offset,
          Part.LayoutObject, Rect);
  if HasShadow(Style) then
    PaintInsetBoxShadowWithin(Context, Rect, Style);
end;

procedure TBoxDecorationPainter.PaintIntoCells(Row: TPhysicalBoxFragment; const RowOffset: TPhysicalOffset;
  Part: TLayoutObject; const PartRect: TPhysicalRect);
var
  I: LongInt;
begin
  for I := 0 to High(Row.Children) do
    if Row.Children[I].Fragment.LayoutObject.IsTableCell then
      PaintIntoCell(TPhysicalBoxFragment(Row.Children[I].Fragment), RowOffset + Row.Children[I].Offset, Part,
        PartRect);
end;

procedure TBoxDecorationPainter.PaintIntoCell(Cell: TPhysicalBoxFragment; const Offset: TPhysicalOffset;
  Part: TLayoutObject; const PartRect: TPhysicalRect);
var
  Rect, Inner: TPhysicalRect;
  Background: TBoxBackground;
  Clips: Boolean;
begin
  if (Cell.Style.Visibility <> Kw.kVisible) or not Part.Style.HasBackground then
    Exit;
  Rect := TPhysicalRect.Create(Offset, Cell.Size);
  Clips := ClipsCell(Cell);
  if Clips then
  begin
    Inner := Rect;
    Inner.Contract(Cell.Border);
    Context.Save;
    Context.Clip(ToPixelSnappedRect(Inner));
  end;
  Background := TBoxBackground.Create(Context, Cell.Style, ContextOf(Cell));
  Background.Geometry.IsCellOfContainer := True;
  Background.Geometry.ElementOffset := Offset - PartRect.Offset;
  Background.Geometry.PositioningSize := PartRect.Size;
  Background.Geometry.PositioningStyle := Part.Style;
  { those of the part, which has none }
  Background.Geometry.Border := Default(TPhysicalBoxStrut);
  Background.Geometry.Padding := Default(TPhysicalBoxStrut);
  Background.Layers := LayersOf(Part.Style);
  Background.Color := BackgroundColorOf(Part.Style);
  Background.Paint(Rect);
  if Clips then
    Context.Restore;
end;

{ --- borders that are shared }

type
  { the lines at an edge between cells }
  TEdges = record
    Borders: TTableBorders;
    PerRow: LongInt;
    { -1 if there is none at Index }
    function At(Index: LongInt): LongInt;
    function CanPaint(Edge: LongInt): Boolean;
    function Width(Edge: LongInt): TLayoutUnit;
    function Style(Edge: LongInt): TBorderStyle;
    function IsInlineAxis(Edge: LongInt): Boolean;
    { 1: A is drawn over B; -1: B over A; 0: neither }
    function Compare(A, B: LongInt): LongInt;
    { how far the lines that cross Edge at its start or its end reach, and whether Edge goes through there }
    procedure Joint(Edge: LongInt; AtEnd: Boolean; out InlineSize, BlockSize: TLayoutUnit; out Wins: Boolean);
  end;

function TEdges.At(Index: LongInt): LongInt;
begin
  if (Index < 0) or (Index > High(Borders.Edges)) then
    Result := -1
  else
    Result := Index;
end;

function TEdges.CanPaint(Edge: LongInt): Boolean;
begin
  Result := (Edge >= 0) and not (Style(Edge) in [kNoBorder, kHiddenBorder]) and (Width(Edge) <> 0);
end;

function TEdges.Width(Edge: LongInt): TLayoutUnit;
begin
  if Edge < 0 then
    Result := LayoutUnit(0)
  else
    Result := Borders.Edges[Edge].BorderWidth;
end;

function TEdges.Style(Edge: LongInt): TBorderStyle;
begin
  if Edge < 0 then
    Result := kNoBorder
  else
    Result := BorderStyleOf(Borders.Edges[Edge].BorderStyle);
end;

function TEdges.IsInlineAxis(Edge: LongInt): Boolean;
begin
  Result := Edge mod PerRow mod 2 <> 0;
end;

function TEdges.Compare(A, B: LongInt): LongInt;
var
  PaintsA, PaintsB: Boolean;
  StyleA, StyleB: TBorderStyle;
begin
  if A = B then
    Exit(0);
  PaintsA := CanPaint(A);
  PaintsB := CanPaint(B);
  if not PaintsA or not PaintsB then
    Exit(Ord(PaintsA) - Ord(PaintsB));
  if Width(A) <> Width(B) then
    if Width(A) > Width(B) then
      Exit(1)
    else
      Exit(-1);
  StyleA := Style(A);
  StyleB := Style(B);
  if StyleA <> StyleB then
    if StyleA > StyleB then
      Exit(1)
    else
      Exit(-1);
  { the one that comes first in the page }
  if Borders.Edges[A].BoxOrder < Borders.Edges[B].BoxOrder then
    Result := 1
  else if Borders.Edges[A].BoxOrder > Borders.Edges[B].BoxOrder then
    Result := -1
  else
    Result := 0;
end;

procedure TEdges.Joint(Edge: LongInt; AtEnd: Boolean; out InlineSize, BlockSize: TLayoutUnit; out Wins: Boolean);
var
  Before, After, Over, Under, InlineBest, BlockBest: LongInt;
  InlineCompare, BlockCompare, Both, Loses: LongInt;
begin
  if IsInlineAxis(Edge) then
    if not AtEnd then
    begin
      Before := At(Edge - 2);
      After := Edge;
      Over := At(Edge - (PerRow + 1));
      Under := At(Edge - 1);
    end
    else
    begin
      Before := Edge;
      After := At(Edge + 2);
      Over := At(Edge - (PerRow - 1));
      Under := At(Edge + 1);
    end
  else if not AtEnd then
  begin
    Before := At(Edge - 1);
    After := At(Edge + 1);
    Over := At(Edge - PerRow);
    Under := Edge;
  end
  else
  begin
    Before := At(Edge + PerRow - 1);
    After := At(Edge + PerRow + 1);
    Over := Edge;
    Under := At(Edge + PerRow);
  end;
  InlineCompare := Compare(Before, After);
  InlineBest := After;
  if InlineCompare = 1 then
    InlineBest := Before;
  BlockSize := Width(InlineBest);
  BlockCompare := Compare(Over, Under);
  BlockBest := Under;
  if BlockCompare = 1 then
    BlockBest := Over;
  InlineSize := Width(BlockBest);
  Both := Compare(InlineBest, BlockBest);
  { with equal ones the start is drawn over by both }
  Loses := 1;
  if AtEnd then
    Loses := -1;
  if IsInlineAxis(Edge) then
    Wins := (Both <> -1) and (InlineCompare <> Loses)
  else
    Wins := (Both <> 1) and (BlockCompare <> Loses);
end;

procedure TBoxDecorationPainter.PaintCollapsedBorders(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Data: TTableFragmentData;
  Edges: TEdges;
  Section: TPhysicalBoxFragment;
  Rows: TSectionFragmentData;
  Converter: TWritingModeConverter;
  I, Edge, Row, Column, InSection, PaintedRow: LongInt;
  Line: TLogicalRect;
  R: TPhysicalRect;
  Width, Half, StartInline, StartBlock, EndInline, EndBlock: TLayoutUnit;
  StartWins, EndWins, IsInline: Boolean;
  Side: TBoxSide;
  Source: TTableEdge;
const
  kSides: array[TTableEdgeSide] of TBoxSide = (kTopSide, kRightSide, kBottomSide, kLeftSide, kTopSide);

  { a line that wins goes on to the far side of the one that it meets }
  procedure Extend(var Start, Size: TLayoutUnit; const AtStart, AtEnd: TLayoutUnit);
  begin
    Half := AtStart / 2;
    if StartWins then
      Half := -Half;
    Start := Start + Half;
    Size := Size - Half;
    Half := AtEnd / 2;
    if not EndWins then
      Half := -Half;
    Size := Size + Half;
  end;

begin
  Data := TTableFragmentData(Table.TableData);
  if (Data = nil) or (Data.CollapsedBorders = nil) then
    Exit;
  Edges.Borders := TTableBorders(Data.CollapsedBorders);
  Edges.PerRow := Edges.Borders.EdgesPerRow;
  if Edges.PerRow = 0 then
    Exit;
  PaintedRow := -1;
  for I := 0 to High(Table.Children) do
  begin
    if not Table.Children[I].Fragment.LayoutObject.IsTableSection then
      Continue;
    Section := TPhysicalBoxFragment(Table.Children[I].Fragment);
    Rows := TSectionFragmentData(Section.TableData);
    if Rows = nil then
      Continue;
    Converter := TWritingModeConverter.Create(Table.Style.GetWritingDirection, Section.Size);
    for Edge := Rows.StartRowIndex * Edges.PerRow to High(Edges.Borders.Edges) do
    begin
      Row := Edge div Edges.PerRow;
      Column := Edge mod Edges.PerRow div 2;
      InSection := Row - Rows.StartRowIndex;
      if InSection > High(Rows.RowOffsets) then
      begin
        { the line below the last row is above the first one of the next section too }
        PaintedRow := Row - 1;
        Break;
      end;
      if not Edges.CanPaint(Edge) then
        Continue;
      IsInline := Edges.IsInlineAxis(Edge);
      Width := Edges.Width(Edge);
      if IsInline then
      begin
        if PaintedRow = Row then
          Continue;
        Line := TLogicalRect.Create(Data.ColumnOffsets[Column], Rows.RowOffsets[InSection] - Width / 2,
          Data.ColumnOffsets[Column + 1] - Data.ColumnOffsets[Column], Width);
      end
      else
      begin
        if InSection = High(Rows.RowOffsets) then
          Continue;
        Line := TLogicalRect.Create(Data.ColumnOffsets[Column] - Width / 2, Rows.RowOffsets[InSection], Width,
          Rows.RowOffsets[InSection + 1] - Rows.RowOffsets[InSection]);
      end;
      Edges.Joint(Edge, False, StartInline, StartBlock, StartWins);
      Edges.Joint(Edge, True, EndInline, EndBlock, EndWins);
      if IsInline then
        Extend(Line.Offset.InlineOffset, Line.Size.InlineSize, StartInline, EndInline)
      else
        Extend(Line.Offset.BlockOffset, Line.Size.BlockSize, StartBlock, EndBlock);
      R := Converter.ToPhysical(Line) + (Table.Children[I].Offset + Offset);
      if IsInline = Table.Style.IsHorizontalWritingMode then
        Side := kTopSide
      else
        Side := kLeftSide;
      Source := Edges.Borders.Edges[Edge];
      DrawBoxSide(Context, ToPixelSnappedRect(R), Side, BorderEdgesOf(Source.Style)[kSides[Source.Side]].Color,
        BorderStyleOf(Source.BorderStyle));
    end;
  end;
end;

end.
