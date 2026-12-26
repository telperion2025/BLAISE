{ blink.fragment_painter - goes through a page that has been laid out, from the back to the front, and draws what is
  there. After Chromium 150's core/paint/box_fragment_painter.cc, inline_box_fragment_painter.cc,
  paint_layer_painter.cc, scoped_paint_state.cc, replaced_painter.cc and view_painter.cc. Copyright The Chromium
  Authors and others, see licences/blink-apple.txt. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE.
  What is different here:
  - the page is drawn once as a whole: nothing is kept for the next time, and nothing is left out because it is outside
    of the window;
  - boxes are in one piece, never spread over several pages or columns;
  - no selection, no caret, no scrollbars, no links for printing, no colours forced by the system;
  - filters and MathML are not there yet. }
unit blink.fragment_painter;

{$mode delphi}{$H+}

interface

uses
  blink.layout_object, blink.image_resource, blink.layout_result, blink.paint_artifact;

{ Fragment is that of all of View }
procedure PaintPage(View: TLayoutView; Fragment: TPhysicalBoxFragment; Images: TImageLoader; Artifact: TPaintArtifact);

implementation

uses
  Math, blink.block_node, gfx.geometry, gfx.transform, skia.blend_mode, cc.paint_op_buffer, blink.background_geometry,
  blink.box_border_painter, blink.box_painter, blink.box_decoration_painter, blink.color, blink.computed_style,
  blink.css_value, blink.css_value_keywords, blink.autofocus, blink.dom, blink.shadow_elements, blink.style_color,
  blink.fill_layer, blink.form_state, blink.qualified_name, blink.font_metrics, blink.graphics_context,
  blink.layout_geometry, blink.layout_style, blink.layout_unit, blink.nine_piece_image_painter, blink.outline_painter,
  blink.paint_layer, blink.paint_property_builder, blink.paint_property_nodes, blink.computed_style_constants,
  blink.replaced_painter, blink.scrollable_overflow, blink.svg_layout, blink.svg_layout_data, blink.svg_painter,
  blink.text_direction, blink.text_painter, blink.theme_painter;

type
  Kw = TCSSValueID;

  { first the backgrounds of all blocks, then floats, then lines with all that is in them, then outlines. The ones
    with Self and Descendants are for layers, which draw what is below them in between }
  TPaintPhase = (kBlockBackgroundPhase, kSelfBlockBackgroundPhase, kDescendantBlockBackgroundsPhase, kFloatPhase,
    kForegroundPhase, kOutlinePhase, kSelfOutlinePhase, kDescendantOutlinesPhase, kTextClipPhase);

  TPagePainter = class
  private
    FView: TLayoutView;
    FImages: TImageLoader;
    FArtifact: TPaintArtifact;
    FDecorations: TBoxDecorationPainter;
    { while an item is drawn; or else nil }
    FContext: TPaintRecorder;
    { whose letters a background is clipped to: a box, or the item of an inline box in the lines of one }
    FMaskBox: TPhysicalBoxFragment;
    FMaskItem: LongInt;
    FMaskOffset: TPhysicalOffset;
    FSVG: TSVGPainter;
    { whose mask is drawn }
    FMasked: TLayoutObject;
    procedure BeginItem;
    procedure EndItem(const VisualRect: TRect);
    procedure PaintTextMask(const MaskRect: TRect);
    procedure PaintSVGMask(Url: TCSSValue; const Box: TRectF; Zoom: Single; Composite: TSkBlendMode;
      AppliesType: Boolean);
    procedure SetViewportFor(Box: TLayoutObject; Style: TComputedStyle);

    procedure Paint(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
    procedure PaintInPhase(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
    procedure PaintObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
    procedure PaintReplacedObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
    procedure PaintDecorations(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure PaintBlockChildren(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
    procedure PaintLines(Container: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
    procedure PaintLineBackground(Container: TPhysicalBoxFragment; Line: TFragmentItem;
      const Offset: TPhysicalOffset);
    procedure PaintItems(Container: TPhysicalBoxFragment; First, Next: LongInt; Phase: TPaintPhase;
      const Offset, ParentOffset: TPhysicalOffset);
    procedure PaintBoxItem(Container: TPhysicalBoxFragment; Index: LongInt; Phase: TPaintPhase;
      const Offset, ParentOffset: TPhysicalOffset);
    procedure PaintInlineBox(Container: TPhysicalBoxFragment; Index: LongInt; Phase: TPaintPhase;
      const Offset: TPhysicalOffset);
    function PieceOf(Container: TPhysicalBoxFragment; Index: LongInt; const Offset: TPhysicalOffset): TInlinePiece;
    procedure PaintInlineDecorations(Container: TPhysicalBoxFragment; Index: LongInt; const Offset: TPhysicalOffset);
    procedure PaintInlineOutline(Container: TPhysicalBoxFragment; Index: LongInt; const Offset: TPhysicalOffset);
    procedure PaintFloats(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
    procedure PaintFloatingItems(Container: TPhysicalBoxFragment; First, Next: LongInt; Phase: TPaintPhase);
    procedure PaintCaretOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure PaintResizerOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure AddOutlineRects(var Rects: TOutlineRects; Fragment: TPhysicalBoxFragment;
      const Offset: TPhysicalOffset; IsAuto: Boolean);
    procedure AddOutlineRectsOfItems(var Rects: TOutlineRects; Container: TPhysicalBoxFragment; First, Last: LongInt;
      const Offset: TPhysicalOffset; IsAuto: Boolean; WithText: Boolean = True);
    procedure PaintOutlineOf(const Rects: TOutlineRects; Style: TComputedStyle);

    procedure PaintViewBackground(Fragment: TPhysicalBoxFragment);
    procedure PaintLayer(Layer: TPaintLayer);
    procedure PaintLayerInPhase(Layer: TPaintLayer; Phase: TPaintPhase);
    procedure PaintLayerInSVG(Layer: TPaintLayer; Artifact: TPaintArtifact);
    procedure PaintMask(Data: TObjectPaint);
  end;

function ForDescendants(Phase: TPaintPhase): TPaintPhase;
begin
  case Phase of
    kDescendantBlockBackgroundsPhase: Result := kBlockBackgroundPhase;
    kDescendantOutlinesPhase: Result := kOutlinePhase;
  else
    Result := Phase;
  end;
end;

function HasOwnLayer(Fragment: TPhysicalFragment): Boolean;
var
  Data: TObjectPaint;
begin
  if not Fragment.IsBox or (Fragment.LayoutObject = nil) then
    Exit(False);
  Data := PaintOf(Fragment.LayoutObject);
  Result := (Data <> nil) and (Data.Layer <> nil);
end;

function IsVisible(Fragment: TPhysicalBoxFragment): Boolean;
begin
  if Fragment.IsHiddenForPaint then
    Exit(False);
  { cells of a row that is hidden can be visible, and show its background }
  Result := (Fragment.Style.Visibility = Kw.kVisible)
    or (Fragment.Style.Display in [TDisplay.kTableRowGroup, TDisplay.kTableRow, TDisplay.kTableColumn,
      TDisplay.kTableColumnGroup]);
end;

{ --- items }

procedure TPagePainter.BeginItem;
begin
  Assert(FContext = nil);
  FContext := FArtifact.BeginItem;
  FDecorations.Context := FContext;
end;

procedure TPagePainter.EndItem(const VisualRect: TRect);
begin
  FContext := nil;
  FDecorations.Context := nil;
  FArtifact.EndItem(VisualRect);
end;

procedure TPagePainter.PaintTextMask(const MaskRect: TRect);
var
  Item: TFragmentItem;
begin
  if FMaskItem < 0 then
    PaintObject(FMaskBox, kTextClipPhase, FMaskOffset)
  else
  begin
    Item := FMaskBox.Items.Items[FMaskItem];
    PaintItems(FMaskBox, FMaskItem + 1, FMaskItem + Item.DescendantsCount, kTextClipPhase, FMaskOffset,
      Item.Rect.Offset);
  end;
end;

procedure TPagePainter.PaintSVGMask(Url: TCSSValue; const Box: TRectF; Zoom: Single; Composite: TSkBlendMode;
  AppliesType: Boolean);
var
  Masker: TLayoutObject;
begin
  Masker := ResourceOfUrl(Url, FMasked, TSVGKind.kMasker);
  if Masker <> nil then
    FSVG.DrawMasker(FContext, Masker, Box, Zoom, Composite, AppliesType);
end;

{ where the window is, for a background that does not move with the page }
procedure TPagePainter.SetViewportFor(Box: TLayoutObject; Style: TComputedStyle);
var
  M: TTransform;
begin
  FDecorations.HasViewport := False;
  if not HasWord(Style.BackgroundAttachment, Kw.kFixed) then
    Exit;
  while Box <> nil do
  begin
    if Box.IsBox and Box.Style.HasTransform then
      Exit;
    Box := Box.Parent;
  end;
  if not SourceToDestinationProjection(PaintOf(FView).State.Transform, FArtifact.State.Transform, M) then
    Exit;
  FDecorations.HasViewport := True;
  FDecorations.Viewport := TPhysicalRect.EnclosingRect(TRectF.Create(ToRoundedRect(
    M.MapRect(TRectF.Create(0, 0, FView.WindowWidth, FView.WindowHeight)))));
end;

{ --- blocks }

procedure TPagePainter.Paint(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
begin
  if Fragment.IsHiddenForPaint then
    Exit;
  { a picture, an inline-block and such in a line is drawn as a whole }
  if Fragment.IsPaintedAtomically and not HasOwnLayer(Fragment) and (Phase <> kTextClipPhase) then
  begin
    if Phase <> kForegroundPhase then
      Exit;
    PaintInPhase(Fragment, kBlockBackgroundPhase);
    PaintInPhase(Fragment, kFloatPhase);
    PaintInPhase(Fragment, kForegroundPhase);
    PaintInPhase(Fragment, kOutlinePhase);
  end
  else
    PaintInPhase(Fragment, Phase);
end;

procedure TPagePainter.PaintInPhase(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
var
  Data: TObjectPaint;
  Before, Own: TPropertyState;
  IsMoved, InBorderBox, InContents: Boolean;
  T: TVector2dF;
begin
  Data := PaintOf(Fragment.LayoutObject);
  if Fragment.LayoutObject.IsReplaced then
  begin
    PaintReplacedObject(Fragment, Phase);
    Exit;
  end;
  if FContext <> nil then
  begin
    { this is drawn for a mask, within another item }
    IsMoved := Data.HasOffsetTranslation and (Data.Layer = nil);
    if IsMoved then
    begin
      T := Data.TransformBefore.Matrix.To2dTranslation;
      FContext.Save;
      FContext.Translate(T.X, T.Y);
    end;
    PaintObject(Fragment, Phase, Data.PaintOffset);
    if IsMoved then
      FContext.Restore;
    Exit;
  end;
  Before := FArtifact.State;
  if Data.HasOffsetTranslation and (Data.Layer = nil) then
  begin
    Own := Before;
    Own.Transform := Data.State.Transform;
    FArtifact.State := Own;
  end;
  Own := FArtifact.State;
  if Phase in [kBlockBackgroundPhase, kSelfBlockBackgroundPhase] then
  begin
    FDecorations.LocateBackground(Fragment, InBorderBox, InContents);
    FDecorations.SkipsBackground := not InBorderBox;
    PaintObject(Fragment, kSelfBlockBackgroundPhase, Data.PaintOffset);
    FDecorations.SkipsBackground := False;
    if InContents then
    begin
      FArtifact.State := Data.Contents;
      FDecorations.IsInContents := True;
      PaintObject(Fragment, kSelfBlockBackgroundPhase, Data.PaintOffset);
      FDecorations.IsInContents := False;
      FArtifact.State := Own;
    end;
  end;
  if not (Phase in [kSelfBlockBackgroundPhase, kSelfOutlinePhase]) then
  begin
    FArtifact.State := Data.Contents;
    case Phase of
      kBlockBackgroundPhase: PaintObject(Fragment, kDescendantBlockBackgroundsPhase, Data.PaintOffset);
      kOutlinePhase: PaintObject(Fragment, kDescendantOutlinesPhase, Data.PaintOffset);
    else
      PaintObject(Fragment, Phase, Data.PaintOffset);
    end;
    FArtifact.State := Own;
  end;
  if Phase = kForegroundPhase then
    PaintCaretOf(Fragment, Data.PaintOffset);
  if (Phase = kForegroundPhase) and not HasOwnLayer(Fragment) then
    PaintResizerOf(Fragment, Data.PaintOffset);
  if Phase in [kOutlinePhase, kSelfOutlinePhase] then
    PaintObject(Fragment, kSelfOutlinePhase, Data.PaintOffset);
  FArtifact.State := Before;
end;

procedure TPagePainter.PaintObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
var
  IsShown: Boolean;
  Rects: TOutlineRects;
begin
  IsShown := IsVisible(Fragment);
  if Phase = kSelfBlockBackgroundPhase then
  begin
    if IsShown then
      PaintDecorations(Fragment, Offset);
    Exit;
  end;
  if Phase <> kSelfOutlinePhase then
  begin
    if Phase <> kFloatPhase then
      if Fragment.Items <> nil then
        PaintLines(Fragment, Phase, Offset)
      else if not Fragment.IsInlineFormattingContext then
        PaintBlockChildren(Fragment, Phase, Offset);
    if (Phase in [kFloatPhase, kTextClipPhase]) and Fragment.HasFloatingDescendantsForPaint then
      PaintFloats(Fragment, Phase);
  end;
  if not IsShown then
    Exit;
  if (Phase = kDescendantBlockBackgroundsPhase) and Fragment.IsTable and Fragment.HasCollapsedBorders then
  begin
    BeginItem;
    FDecorations.PaintCollapsedBorders(Fragment, Offset);
    EndItem(BoxVisualRect(TPhysicalRect.Create(Offset, Fragment.Size), Fragment.Style));
  end;
  if (Phase in [kOutlinePhase, kSelfOutlinePhase]) and Fragment.Style.HasOutline then
  begin
    Rects := nil;
    AddOutlineRects(Rects, Fragment, Offset, Fragment.Style.OutlineStyleIsAuto);
    PaintOutlineOf(Rects, Fragment.Style);
  end;
end;

procedure TPagePainter.PaintDecorations(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Rect, Visible: TPhysicalRect;
  Shown, Whole: TRect;
begin
  if Fragment.LayoutObject = FView then
  begin
    PaintViewBackground(Fragment);
    Exit;
  end;
  if not FDecorations.NeedsPaint(Fragment) then
    Exit;
  SetViewportFor(Fragment.LayoutObject, Fragment.Style);
  Rect := TPhysicalRect.Create(Offset, Fragment.Size);
  FMaskBox := Fragment;
  FMaskItem := -1;
  FMaskOffset := Offset;
  if FDecorations.IsInContents then
  begin
    Rect := ScrollableOverflowOf(Fragment) + Offset;
    Rect.Expand(Fragment.Border);
    Visible := TPhysicalRect.Create(Offset, Fragment.Size);
    Visible.Contract(Fragment.Border);
    Shown := ToPixelSnappedRect(Visible);
    Visible.Size := ScrolledAreaOf(Fragment).Size;
    Whole := ToPixelSnappedRect(Visible);
    Shown.Width := Max(Shown.Width, Whole.Width);
    Shown.Height := Max(Shown.Height, Whole.Height);
  end
  else
    Shown := BoxVisualRect(Rect, Fragment.Style);
  BeginItem;
  FDecorations.Paint(Fragment, Rect);
  EndItem(Shown);
end;

procedure TPagePainter.PaintReplacedObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
var
  Data: TObjectPaint;
  Before, Own: TPropertyState;
  VisualRect: TRect;
  Rects: TOutlineRects;
begin
  if (FContext <> nil) or not (Phase in [kBlockBackgroundPhase, kSelfBlockBackgroundPhase, kForegroundPhase,
    kOutlinePhase, kSelfOutlinePhase]) or (Fragment.Style.Visibility <> Kw.kVisible)
    and not ((Phase = kForegroundPhase) and (Fragment.LayoutObject is TLayoutSVGRoot)) then
    Exit;
  Data := PaintOf(Fragment.LayoutObject);
  Before := FArtifact.State;
  if Data.HasOffsetTranslation and (Data.Layer = nil) then
  begin
    Own := Before;
    Own.Transform := Data.State.Transform;
    FArtifact.State := Own;
  end;
  case Phase of
    kBlockBackgroundPhase, kSelfBlockBackgroundPhase:
      PaintDecorations(Fragment, Data.PaintOffset);
    kOutlinePhase, kSelfOutlinePhase:
      if Fragment.Style.HasOutline then
      begin
        SetLength(Rects, 1);
        Rects[0] := TPhysicalRect.Create(Data.PaintOffset, Fragment.Size);
        PaintOutlineOf(Rects, Fragment.Style);
      end;
  else
    if Fragment.LayoutObject is TLayoutSVGRoot then
    begin
      if not ToPixelSnappedRect(TPhysicalRect.Create(Data.PaintOffset, Fragment.Size)).IsEmpty then
      begin
        FArtifact.State := Data.Contents;
        FSVG.PaintRoot(Fragment.LayoutObject);
      end;
    end
    else if NeedsPaintReplaced(Fragment, FImages, Data.PaintOffset, VisualRect) then
    begin
      FArtifact.State := Data.Contents;
      BeginItem;
      PaintReplaced(FContext, Fragment, FImages, Data.PaintOffset);
      EndItem(VisualRect);
    end;
  end;
  FArtifact.State := Before;
end;

procedure TPagePainter.PaintBlockChildren(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase;
  const Offset: TPhysicalOffset);
var
  I: LongInt;
  Child: TPhysicalBoxFragment;
begin
  for I := 0 to High(Fragment.Children) do
  begin
    Child := TPhysicalBoxFragment(Fragment.Children[I].Fragment);
    if Child.IsFloating then
      Continue;
    if not HasOwnLayer(Child) then
      Paint(Child, ForDescendants(Phase))
    else if Phase = kTextClipPhase then
      PaintObject(Child, Phase, Offset + Fragment.Children[I].Offset);
  end;
end;

{ in a field that has the focus, before the first letter }
procedure TPagePainter.PaintCaretOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
const
  kWidth = 1;
var
  Style: TComputedStyle;
  Host: TElement;
  Caret, Line: TPhysicalRect;
  Room, X: TLayoutUnit;
  Item: TFragmentItem;
  Metrics: TFontMetrics;
  Color: TColor;
begin
  if not (Fragment.LayoutObject.Node is TElement) or
    (ShadowPartOf(Fragment.LayoutObject.Node) <> TShadowPart.kInnerEditor) then
    Exit;
  Host := TElement(Fragment.LayoutObject.Node).ShadowHost;
  Style := Fragment.Style;
  if not ShowsCaret(Host) or (Style.Visibility <> Kw.kVisible) or not Style.IsHorizontalWritingMode then
    Exit;
  Caret.Width := LayoutUnit(kWidth);
  if (Fragment.Items <> nil) and (Length(Fragment.Items.Items) > 1)
    and (Fragment.Items.Items[1].ItemType = TFragmentItemType.kText) then
  begin
    Line := Fragment.Items.Items[0].Rect;
    Item := Fragment.Items.Items[1];
    Caret := Item.Rect;
    if Odd(Item.BidiLevel) then
      Caret.Left := Caret.Left + Caret.Width;
    Caret.Width := LayoutUnit(kWidth);
    if Style.GetDirection = TTextDirection.kRtl then
      Room := Line.Right
    else
      Room := MaxLayoutUnit(Fragment.Size.Width, Line.Right);
    Room := Room - Caret.Width;
    Caret.Left := LayoutUnit(MinLayoutUnit(Caret.Left, Room).Round);
  end
  else
  begin
    { there is no line, but a place for one }
    Metrics := Style.Font.PrimaryFont.FontMetrics;
    Room := Fragment.Size.Width - Caret.Width;
    X := LayoutUnit(0);
    if Style.GetDirection = TTextDirection.kRtl then
      X := Room;
    case Style.TextAlign of
      Kw.kCenter, Kw.kWebkitCenter: X := Fragment.Size.Width / 2;
      Kw.kRight, Kw.kWebkitRight: X := Room;
      Kw.kLeft, Kw.kWebkitLeft: X := LayoutUnit(0);
      Kw.kEnd: X := Room - X;
    end;
    Caret.Left := MinLayoutUnit(X, Room);
    Caret.Height := LayoutUnit(Metrics.Height);
    Caret.Top := (Style.ComputedLineHeight - Caret.Height) / 2;
  end;
  Caret := Caret + Offset;
  BeginItem;
  Color := Style.CurrentColor;
  if not IsWordValue(Style.CaretColor, Kw.kAuto) then
    Color := ResolveColor(Style.CaretColor, Color);
  FContext.FillRect(ToPixelSnappedRect(Caret), Color);
  EndItem(ToPixelSnappedRect(Caret));
end;

{ the corner to pull at. It lies above what the box contains }
procedure TPagePainter.PaintResizerOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Corner: TRect;
begin
  if (Fragment.Style.Resize = Kw.kNone) or (Fragment.Style.StyleType <> kPseudoIdNone)
    or not Fragment.Style.IsScrollContainer or (Fragment.Style.Visibility <> Kw.kVisible) then
    Exit;
  Corner := ResizerCorner(Fragment, Offset);
  BeginItem;
  PaintResizer(FContext, Corner, IsResizerOnLeft(Fragment.Style));
  EndItem(Corner);
end;

procedure TPagePainter.PaintOutlineOf(const Rects: TOutlineRects; Style: TComputedStyle);
var
  VisualRect: TRect;
begin
  if (Rects = nil) or not OutlineVisualRect(Rects, Style, VisualRect) then
    Exit;
  BeginItem;
  PaintOutline(FContext, Rects, Style);
  EndItem(VisualRect);
end;

{ --- lines }

procedure TPagePainter.PaintLines(Container: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
var
  I: LongInt;
  Items: TFragmentItems;
  Item: TFragmentItem;
begin
  Items := Container.Items;
  Phase := ForDescendants(Phase);
  I := 0;
  if Phase in [kBlockBackgroundPhase, kDescendantBlockBackgroundsPhase] then
  begin
    { only blocks that are in an inline }
    while I <= High(Items.Items) do
    begin
      Item := Items.Items[I];
      Inc(I);
      if Item.Line <> nil then
      begin
        if not Item.Line.IsBlockInInline then
          Inc(I, Item.DescendantsCount - 1);
      end
      else if Item.Box <> nil then
        if HasOwnLayer(Item.Box) then
          Inc(I, Item.DescendantsCount - 1)
        else if Item.Box.IsBlockInInline and not Item.Box.IsHiddenForPaint then
          PaintBoxItem(Container, I - 1, Phase, Offset, Default(TPhysicalOffset));
    end;
    Exit;
  end;
  if not (Phase in [kForegroundPhase, kTextClipPhase, kOutlinePhase]) then
    Exit;
  while I <= High(Items.Items) do
  begin
    Item := Items.Items[I];
    if Item.ItemType = TFragmentItemType.kLine then
    begin
      if (Phase = kForegroundPhase) and (Item.Line.StyleVariant = TStyleVariant.kFirstLine) then
        PaintLineBackground(Container, Item, Offset);
      PaintItems(Container, I + 1, I + Item.DescendantsCount, Phase, Offset, Item.Rect.Offset);
    end
    else if (Item.Box <> nil) and not Item.Box.IsFloating and Item.LayoutObject.IsListMarker then
      PaintBoxItem(Container, I, Phase, Offset, Default(TPhysicalOffset));
    Inc(I, Item.DescendantsCount);
  end;
end;

{ of ::first-line }
procedure TPagePainter.PaintLineBackground(Container: TPhysicalBoxFragment; Line: TFragmentItem;
  const Offset: TPhysicalOffset);
var
  Style: TComputedStyle;
  Piece: TInlinePiece;
  Text: TFontHeight;
begin
  Style := Line.Line.Style;
  if (Style = Container.LayoutObject.Style) or (Style.Visibility <> Kw.kVisible) then
    Exit;
  Text := Style.Font.PrimaryFont.FontMetrics.GetFontHeight(Style.GetFontBaseline);
  Piece := Default(TInlinePiece);
  Piece.Style := Style;
  Piece.Border := Container.Border;
  Piece.Padding := Container.Padding;
  Piece.Sides := kAllSides;
  Piece.Rect.Offset := Offset + Line.Rect.Offset;
  if Style.IsHorizontalWritingMode then
  begin
    Piece.Rect.Top := Piece.Rect.Top + Line.Line.Metrics.Ascent - Text.Ascent;
    Piece.Rect.Size := TPhysicalSize.Create(Line.Rect.Width, Text.LineHeight);
  end
  else
  begin
    Piece.Rect.Left := Piece.Rect.Left + Line.Rect.Width - Line.Line.Metrics.Ascent - Text.Descent;
    Piece.Rect.Size := TPhysicalSize.Create(Text.LineHeight, Line.Rect.Height);
  end;
  SetViewportFor(Container.LayoutObject, Style);
  FMaskBox := Container;
  FMaskItem := -1;
  FMaskOffset := Offset;
  BeginItem;
  FDecorations.PaintInline(Piece);
  EndItem(BoxVisualRect(Piece.Rect, Style));
end;

{ Offset: of Container. ParentOffset: of the line or the inline box around these, within Container }
procedure TPagePainter.PaintItems(Container: TPhysicalBoxFragment; First, Next: LongInt; Phase: TPaintPhase;
  const Offset, ParentOffset: TPhysicalOffset);
var
  Item: TFragmentItem;
  Rect: TPhysicalRect;
begin
  while First < Next do
  begin
    Item := Container.Items.Items[First];
    case Item.ItemType of
      TFragmentItemType.kText:
        if not Item.IsHiddenForPaint and (Phase in [kForegroundPhase, kTextClipPhase]) and IsTextVisible(Item) then
        begin
          Rect := TextRectOf(Item, ParentOffset, Offset);
          if Phase = kTextClipPhase then
            PaintText(FContext, Container, First, Rect, Offset, True)
          else
          begin
            BeginItem;
            PaintText(FContext, Container, First, Rect, Offset, False);
            EndItem(TextVisualRect(Container, First, Rect));
          end;
        end;
      TFragmentItemType.kBox:
        if not Item.IsHiddenForPaint then
          PaintBoxItem(Container, First, Phase, Offset, ParentOffset);
      TFragmentItemType.kLine:
        PaintItems(Container, First + 1, First + Item.DescendantsCount, Phase, Offset, ParentOffset);
    end;
    Inc(First, Item.DescendantsCount);
  end;
end;

procedure TPagePainter.PaintBoxItem(Container: TPhysicalBoxFragment; Index: LongInt; Phase: TPaintPhase;
  const Offset, ParentOffset: TPhysicalOffset);
var
  Item: TFragmentItem;
begin
  Item := Container.Items.Items[Index];
  { an inline with nothing to draw of its own }
  if Item.Box = nil then
  begin
    PaintItems(Container, Index + 1, Index + Item.DescendantsCount, Phase, Offset, ParentOffset);
    Exit;
  end;
  if HasOwnLayer(Item.Box) and (Phase <> kTextClipPhase) or Item.Box.IsFloating then
    Exit;
  if Item.Box.BoxType = TBoxType.kInlineBox then
    PaintInlineBox(Container, Index, Phase, Offset)
  else if (Item.Box.BoxType = TBoxType.kAtomicInline) or Item.LayoutObject.IsListMarker then
    Paint(Item.Box, Phase)
  else
    Paint(Item.Box, ForDescendants(Phase));
end;

procedure TPagePainter.PaintInlineBox(Container: TPhysicalBoxFragment; Index: LongInt; Phase: TPaintPhase;
  const Offset: TPhysicalOffset);
var
  Item: TFragmentItem;
begin
  Item := Container.Items.Items[Index];
  if Phase = kForegroundPhase then
    PaintInlineDecorations(Container, Index, Offset);
  if Phase = kSelfBlockBackgroundPhase then
    Exit;
  if Phase <> kSelfOutlinePhase then
  begin
    if Phase <> kFloatPhase then
      PaintItems(Container, Index + 1, Index + Item.DescendantsCount, ForDescendants(Phase), Offset,
        Item.Rect.Offset);
    if (Phase in [kFloatPhase, kTextClipPhase]) and Item.Box.HasFloatingDescendantsForPaint then
      PaintFloatingItems(Container, Index + 1, Index + Item.DescendantsCount, Phase);
  end;
  if (Phase in [kOutlinePhase, kSelfOutlinePhase]) and IsVisible(Item.Box) and Item.Style.HasOutline then
    PaintInlineOutline(Container, Index, Offset);
end;

function TPagePainter.PieceOf(Container: TPhysicalBoxFragment; Index: LongInt; const Offset: TPhysicalOffset):
  TInlinePiece;
var
  Item, Other: TFragmentItem;
  Style: TComputedStyle;
  Before, After, Size: TLayoutUnit;
  I: LongInt;

  { all pieces side by side, with Start before this one }
  function StripFrom(const Rect: TPhysicalRect; const Start: TLayoutUnit): TPhysicalRect;
  begin
    Result := Rect;
    if Style.IsHorizontalWritingMode then
    begin
      Result.Left := Result.Left - Start;
      Result.Width := Result.Width + Before + After;
    end
    else
    begin
      Result.Top := Result.Top - Start;
      Result.Height := Result.Height + Before + After;
    end;
  end;

begin
  Item := Container.Items.Items[Index];
  Style := Item.Style;
  Result.Style := Style;
  Result.Border := Item.Box.Border;
  Result.Padding := Item.Box.Padding;
  Result.Rect := TPhysicalRect.Create(Offset + Item.Rect.Offset, Item.Box.Size);
  Result.Sides := SidesOf(Item.Box);
  { its background goes on from one line to the next }
  Before := LayoutUnit(0);
  After := LayoutUnit(0);
  Result.HasOthers := False;
  for I := 0 to High(Container.Items.Items) do
  begin
    Other := Container.Items.Items[I];
    if (Other.LayoutObject <> Item.LayoutObject) or (Other = Item) or (Other.Box = nil) then
      Continue;
    Result.HasOthers := True;
    if Style.IsHorizontalWritingMode then
      Size := Other.Box.Size.Width
    else
      Size := Other.Box.Size.Height;
    if I < Index then
      Before := Before + Size
    else
      After := After + Size;
  end;
  Result.HasOthers := Result.HasOthers and (Style.BoxDecorationBreak <> Kw.kClone);
  Result.BorderStrip := StripFrom(Result.Rect, Before);
  if Style.GetDirection = TTextDirection.kLtr then
    Result.Strip := Result.BorderStrip
  else
    Result.Strip := StripFrom(Result.Rect, After);
end;

procedure TPagePainter.PaintInlineDecorations(Container: TPhysicalBoxFragment; Index: LongInt;
  const Offset: TPhysicalOffset);
var
  Item: TFragmentItem;
  Style: TComputedStyle;
  Piece: TInlinePiece;
begin
  Item := Container.Items.Items[Index];
  Style := Item.Style;
  if (Style.Visibility <> Kw.kVisible) or Item.Box.IsOpaque or not Style.HasBoxDecorationBackground then
    Exit;
  Piece := PieceOf(Container, Index, Offset);
  SetViewportFor(Item.LayoutObject, Style);
  FMaskBox := Container;
  FMaskItem := Index;
  FMaskOffset := Offset;
  BeginItem;
  FDecorations.PaintInline(Piece);
  EndItem(BoxVisualRect(Piece.Rect, Style));
end;

{ a control shows nothing of what does not fit into it }
function HasControlClip(AnObject: TLayoutObject): Boolean;
var
  Element: TElement;
begin
  if not (AnObject.Node is TElement) then
    Exit(False);
  Element := TElement(AnObject.Node);
  Result := IsTextField(Element) or (AnObject.Style.EffectiveAppearance = TAppearance.kMenulist)
    or (Element.HTMLTag = kInputTag) and (GetInputType(Element) in [TInputType.kButton, TInputType.kSubmit,
    TInputType.kReset]);
end;

{ IsAuto: what is in it and does not fit into it counts too }
procedure TPagePainter.AddOutlineRects(var Rects: TOutlineRects; Fragment: TPhysicalBoxFragment;
  const Offset: TPhysicalOffset; IsAuto: Boolean);
var
  I: LongInt;
  Child: TPhysicalFragment;
begin
  if not Fragment.LayoutObject.IsAnonymousBlockFlow then
    Insert(TPhysicalRect.Create(Offset, Fragment.Size), Rects, Length(Rects));
  if not IsAuto or (Fragment.Style.OverflowX <> Kw.kVisible) or (Fragment.Style.OverflowY <> Kw.kVisible)
    or HasControlClip(Fragment.LayoutObject) then
    Exit;
  if Fragment.Items <> nil then
  begin
    AddOutlineRectsOfItems(Rects, Fragment, 0, High(Fragment.Items.Items), Offset, True);
    Exit;
  end;
  for I := 0 to High(Fragment.Children) do
  begin
    Child := Fragment.Children[I].Fragment;
    if Child.IsBox and not Child.IsOutOfFlow and not Child.LayoutObject.IsListMarker then
      AddOutlineRects(Rects, TPhysicalBoxFragment(Child), Offset + Fragment.Children[I].Offset, True);
  end;
end;

{ not of inline boxes, but of what stands in them }
procedure TPagePainter.AddOutlineRectsOfItems(var Rects: TOutlineRects; Container: TPhysicalBoxFragment; First,
  Last: LongInt; const Offset: TPhysicalOffset; IsAuto, WithText: Boolean);
var
  I: LongInt;
  Item: TFragmentItem;
begin
  I := First;
  while I <= Last do
  begin
    Item := Container.Items.Items[I];
    Inc(I);
    { an inline box in another one: only what is no text }
    if (Item.Box <> nil) and (Item.Box.BoxType = TBoxType.kInlineBox) then
    begin
      AddOutlineRectsOfItems(Rects, Container, I, I + Item.DescendantsCount - 2, Offset, IsAuto, False);
      I := I - 1 + Item.DescendantsCount;
    end
    else if (Item.ItemType = TFragmentItemType.kText) and IsAuto and WithText then
      Insert(Item.Rect + Offset, Rects, Length(Rects))
    else if Item.Box <> nil then
    begin
      if not Item.LayoutObject.IsListMarker then
        AddOutlineRects(Rects, Item.Box, Offset + Item.Rect.Offset, IsAuto);
      I := I - 1 + Item.DescendantsCount;
    end;
  end;
end;

{ around all pieces at once, and what stands in them }
procedure TPagePainter.PaintInlineOutline(Container: TPhysicalBoxFragment; Index: LongInt;
  const Offset: TPhysicalOffset);
var
  Items: TArray<TFragmentItem>;
  I: LongInt;
  Rects: TOutlineRects;

begin
  Items := Container.Items.Items;
  for I := 0 to Index - 1 do
    if (Items[I].LayoutObject = Items[Index].LayoutObject) and (Items[I].Box <> nil) then
      Exit;
  Rects := nil;
  for I := Index to High(Items) do
  begin
    if (Items[I].LayoutObject <> Items[Index].LayoutObject) or (Items[I].Box = nil) then
      Continue;
    if ((Items[I].Rect.Width <> 0) or (Items[I].Rect.Height <> 0)) and not Items[I].Box.IsOpaque then
      Insert(Items[I].Rect + Offset, Rects, Length(Rects));
    AddOutlineRectsOfItems(Rects, Container, I + 1, I + Items[I].DescendantsCount - 1, Offset,
      Items[Index].Style.OutlineStyleIsAuto);
  end;
  PaintOutlineOf(Rects, Items[Index].Style);
end;

{ --- floats }

function PhaseOfFloat(Phase: TPaintPhase): TPaintPhase;
begin
  Result := Phase;
  if Phase = kFloatPhase then
    Result := kForegroundPhase;
end;

procedure TPagePainter.PaintFloats(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
var
  Data: TObjectPaint;
  Before: TPropertyState;
  I: LongInt;
  Child: TPhysicalBoxFragment;
begin
  Before := FArtifact.State;
  if FContext = nil then
  begin
    Data := PaintOf(Fragment.LayoutObject);
    if (Data <> nil) and Fragment.LayoutObject.IsBox then
      FArtifact.State := Data.Contents;
  end;
  for I := 0 to High(Fragment.Children) do
  begin
    if not Fragment.Children[I].Fragment.IsBox or HasOwnLayer(Fragment.Children[I].Fragment) then
      Continue;
    Child := TPhysicalBoxFragment(Fragment.Children[I].Fragment);
    if Child.IsFloating then
      Paint(Child, PhaseOfFloat(Phase))
    else if Child.IsPaintedAtomically or not Child.HasFloatingDescendantsForPaint then
      Continue
    else if Child.LayoutObject.HasNonVisibleOverflow then
      Paint(Child, Phase)
    else
      PaintFloats(Child, Phase);
  end;
  if Fragment.Items <> nil then
    PaintFloatingItems(Fragment, 0, Length(Fragment.Items.Items), Phase);
  FArtifact.State := Before;
end;

procedure TPagePainter.PaintFloatingItems(Container: TPhysicalBoxFragment; First, Next: LongInt; Phase: TPaintPhase);
var
  Item: TFragmentItem;
begin
  while First < Next do
  begin
    Item := Container.Items.Items[First];
    Inc(First);
    if Item.Box = nil then
      Continue;
    if HasOwnLayer(Item.Box) then
      Inc(First, Item.DescendantsCount - 1)
    else if Item.Box.IsFloating then
      Paint(Item.Box, PhaseOfFloat(Phase))
    else if Item.Box.IsBlockInInline and Item.Box.HasFloatingDescendantsForPaint then
      Paint(Item.Box, Phase);
  end;
end;

{ --- the background of the page }

procedure TPagePainter.PaintViewBackground(Fragment: TPhysicalBoxFragment);
var
  Style: TComputedStyle;
  ViewData, RootData: TObjectPaint;
  Before, Own: TPropertyState;
  Color, Base: TColor;
  Window, Where: TRect;
  ImageOffset: TPhysicalOffset;
  RootBox: TLayoutObject;
  Background: TBoxBackground;
  Last, I: LongInt;
  IsSeparate, HasBackdrop, HasOwnEffect: Boolean;
  M: TTransform;
begin
  Style := FView.Style;
  ViewData := PaintOf(FView);
  { what is below all }
  Base := TColor.FromRGB(255, 255, 255);
  if FView.IsTransparent then
    Base := TColor.FromRGBA32(0);
  Window := TRect.Create(0, 0, FView.WindowWidth, FView.WindowHeight);
  RootBox := nil;
  RootData := nil;
  if FView.Document.DocumentElement <> nil then
    RootBox := LayoutObjectOf(FView.Document.DocumentElement);
  if (RootBox <> nil) and RootBox.IsBox then
    RootData := PaintOf(RootBox);
  Before := FArtifact.State;
  Own := ViewData.Contents;
  HasBackdrop := False;
  HasOwnEffect := False;
  FArtifact.State := Own;
  if (RootData <> nil) and (RootData.Fragment <> nil) and Style.HasBackground then
  begin
    { if the root is moved, or half transparent, then so is its background }
    Own := RootData.State;
    Own.Transform := RootData.TransformBefore;
    if Own <> ViewData.Contents then
    begin
      HasBackdrop := True;
      HasOwnEffect := Own.Effect <> ViewData.Contents.Effect;
      BeginItem;
      FContext.FillRect(Window, Base);
      EndItem(Window);
    end;
  end;
  FArtifact.State := Own;
  Where := Window;
  if (RootData = nil) or (RootData.Fragment = nil) then
  begin
    BeginItem;
    FContext.FillRect(Window, Base);
    EndItem(Window);
    FArtifact.State := Before;
    Exit;
  end;
  if Own.Transform <> ViewData.Contents.Transform then
  begin
    if SourceToDestinationProjection(ViewData.Contents.Transform, Own.Transform, M) then
      Where := gfx.geometry.ToEnclosingRect(M.MapRect(TRectF.Create(Window)))
    else
      Where := TRect.Create(0, 0, 0, 0);
    ImageOffset := TPhysicalOffset.Create(LayoutUnit(Where.X), LayoutUnit(Where.Y));
  end
  else
    ImageOffset := -RootData.PaintOffset;
  if Where.IsEmpty then
  begin
    FArtifact.State := Before;
    Exit;
  end;
  Color := BackgroundColorOf(Style);
  Background := TBoxBackground.Create(nil, Style, TBackgroundContext.Create(Style, RootData.Fragment.Border,
    RootData.Fragment.Padding));
  Background.Layers := FDecorations.LayersOf(Style);
  IsSeparate := NeedOwnLayer(Background.Layers, Last);
  if HasOwnEffect then
    IsSeparate := True
  else if Color.IsOpaque then
    IsSeparate := False;
  SetViewportFor(FView, Style);
  Background.Geometry.IsView := True;
  Background.Geometry.PositioningStyle := RootBox.Style;
  Background.Geometry.PositioningSize := RootData.Fragment.Size;
  Background.Geometry.ElementOffset := ImageOffset;
  Background.Geometry.HasViewport := FDecorations.HasViewport;
  Background.Geometry.Viewport := FDecorations.Viewport;
  BeginItem;
  Background.Context := FContext;
  if IsSeparate and not HasOwnEffect then
  begin
    FContext.FillRect(Where, Base);
    FContext.BeginLayer(Single(1));
  end;
  if IsSeparate then
  begin
    if not Color.IsFullyTransparent then
      FContext.FillRect(Where, Color, kSkBlendSrc);
  end
  else
    FContext.FillRect(Where, Base.Blend(Color));
  for I := Last downto 0 do
    Background.PaintLayer(Background.Layers[I], TPhysicalRect.EnclosingRect(TRectF.Create(Where)));
  if IsSeparate and not HasOwnEffect then
    FContext.EndLayer;
  if HasBackdrop then
    Where.Union(Window);
  EndItem(Where);
  FArtifact.State := Before;
end;

{ --- layers }

procedure TPagePainter.PaintLayerInPhase(Layer: TPaintLayer; Phase: TPaintPhase);
var
  Data: TObjectPaint;
  I: LongInt;
  Item: TFragmentItem;
begin
  Data := PaintOf(Layer.LayoutObject);
  if Data.Fragment <> nil then
    Paint(Data.Fragment, Phase)
  else if Data.Container <> nil then
    for I := 0 to High(Data.Container.Items.Items) do
    begin
      Item := Data.Container.Items.Items[I];
      if (Item.LayoutObject = Layer.LayoutObject) and (Item.Box <> nil) then
        PaintInlineBox(Data.Container, I, Phase, Data.PaintOffset);
    end;
end;

procedure TPagePainter.PaintLayer(Layer: TPaintLayer);
const
  { less is not to be seen }
  kLeastOpacity: Single = 0.0004;
var
  Style: TComputedStyle;
  Data: TObjectPaint;
  Own: TPropertyState;
  I: LongInt;
begin
  Style := Layer.LayoutObject.Style;
  if (Style.Opacity < kLeastOpacity) and not Style.HasBackdropFilter and not Style.HasWillChange('opacity') then
    Exit;
  Data := PaintOf(Layer.LayoutObject);
  { it takes no part in the layout }
  if (Data.Fragment = nil) and (Data.Container = nil) then
    Exit;
  Own := Data.State;
  FArtifact.State := Own;
  FArtifact.ForceNewChunk;
  PaintLayerInPhase(Layer, kSelfBlockBackgroundPhase);
  for I := 0 to High(Layer.Negative) do
    PaintLayer(Layer.Negative[I]);
  FArtifact.State := Own;
  FArtifact.ForceNewChunk;
  PaintLayerInPhase(Layer, kDescendantBlockBackgroundsPhase);
  PaintLayerInPhase(Layer, kFloatPhase);
  PaintLayerInPhase(Layer, kForegroundPhase);
  PaintLayerInPhase(Layer, kDescendantOutlinesPhase);
  if Style.HasOutline then
    PaintLayerInPhase(Layer, kSelfOutlinePhase);
  for I := 0 to High(Layer.NormalFlow) do
    PaintLayer(Layer.NormalFlow[I]);
  for I := 0 to High(Layer.Positive) do
    PaintLayer(Layer.Positive[I]);
  if Data.Fragment <> nil then
  begin
    FArtifact.State := Own;
    PaintResizerOf(Data.Fragment, Data.PaintOffset);
  end;
  if Data.Mask <> nil then
    if (Layer.LayoutObject.SVG <> nil) and (Layer.LayoutObject.SVG.Kind = TSVGKind.kForeignObject) then
      FSVG.PaintMask(Layer.LayoutObject)
    else
      PaintMask(Data);
  if Data.ClipPathMask <> nil then
    FSVG.PaintClipPathMask(Layer.LayoutObject);
end;

{ what lies on it and is not opaque lets nothing through }
procedure TPagePainter.PaintMask(Data: TObjectPaint);
var
  Own: TPropertyState;
  Rect: TPhysicalRect;
  Items: TFragmentItems;
  Piece: TInlinePiece;
  I: LongInt;

  procedure Finish(const Place: TPhysicalRect);
  var
    Outer: TPhysicalRect;
  begin
    Outer := Place;
    Outer.Expand(MaskBoxImageOutsets(Data.LayoutObject.Style));
    EndItem(UnionRects(BoxVisualRect(Place, Data.LayoutObject.Style), gfx.geometry.ToEnclosingRect(Outer.ToRectF)));
  end;

begin
  if Data.LayoutObject.Style.Visibility <> Kw.kVisible then
    Exit;
  Own := Data.State;
  Own.Clip := Data.Mask.OutputClip;
  Own.Effect := Data.Mask;
  FArtifact.State := Own;
  FMasked := Data.LayoutObject;
  if Data.Fragment <> nil then
  begin
    Rect := TPhysicalRect.Create(Data.PaintOffset, Data.Fragment.Size);
    BeginItem;
    FDecorations.PaintMask(Data.Fragment, Rect);
    Finish(Rect);
    Exit;
  end;
  Items := Data.Container.Items;
  for I := 0 to High(Items.Items) do
    if (Items.Items[I].LayoutObject = Data.LayoutObject) and (Items.Items[I].Box <> nil) then
    begin
      Piece := PieceOf(Data.Container, I, Data.PaintOffset);
      BeginItem;
      FDecorations.PaintInlineMask(Piece, Data.LayoutObject);
      Finish(Piece.Rect);
    end;
end;

{ a foreignObject, perhaps in the middle of something else }
procedure TPagePainter.PaintLayerInSVG(Layer: TPaintLayer; Artifact: TPaintArtifact);
var
  Outer: TPaintArtifact;
  OuterContext: TPaintRecorder;
begin
  Outer := FArtifact;
  OuterContext := FContext;
  FArtifact := Artifact;
  FContext := nil;
  PaintLayer(Layer);
  FArtifact := Outer;
  FContext := OuterContext;
  FDecorations.Context := OuterContext;
end;

type
  { what is taken from other files needs layers and properties too }
  TFilesInPage = class
    Images: TImageLoader;
    Trees: TPropertyTrees;
    Layers: array of TPaintLayerTree;
    procedure Prepare(View: TLayoutView);
    destructor Destroy; override;
  end;

procedure TFilesInPage.Prepare(View: TLayoutView);
begin
  if PaintOf(View) <> nil then
    Exit;
  SetLength(Layers, Length(Layers) + 1);
  Layers[High(Layers)] := TPaintLayerTree.Create(View, LayoutPage(View).Box);
  BuildPaintProperties(View, Images, Trees);
end;

destructor TFilesInPage.Destroy;
var
  I: SizeInt;
begin
  for I := 0 to High(Layers) do
    Layers[I].Free;
  inherited;
end;

procedure PaintPage(View: TLayoutView; Fragment: TPhysicalBoxFragment; Images: TImageLoader; Artifact: TPaintArtifact);
var
  Layers: TPaintLayerTree;
  Painter: TPagePainter;
  Files: TFilesInPage;
begin
  Files := TFilesInPage.Create;
  Files.Trees := Artifact.Trees;
  Files.Images := Images;
  View.OnFileNeeded := Files.Prepare;
  Layers := TPaintLayerTree.Create(View, Fragment);
  try
    BuildPaintProperties(View, Images, Artifact.Trees);
    Painter := TPagePainter.Create;
    try
      Painter.FView := View;
      Painter.FImages := Images;
      Painter.FArtifact := Artifact;
      Painter.FDecorations := TBoxDecorationPainter.Create(Images);
      Painter.FDecorations.OnPaintText := Painter.PaintTextMask;
      Painter.FDecorations.OnPaintSVGMask := Painter.PaintSVGMask;
      Painter.FSVG := TSVGPainter.Create(Images, Artifact);
      Painter.FSVG.OnPaintLayer := Painter.PaintLayerInSVG;
      Painter.PaintLayer(Layers.Root);
    finally
      Painter.FSVG.Free;
      Painter.FDecorations.Free;
      Painter.Free;
    end;
  finally
    View.OnFileNeeded := nil;
    Layers.Free;
    Files.Free;
  end;
end;

end.
