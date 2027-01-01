{ blink.fragment_painter - goes through a page that has been laid out, from the back to the front, and draws what is
  there. After Chromium 150's core/paint/box_fragment_painter.cc, inline_box_fragment_painter.cc,
  paint_layer_painter.cc, scoped_paint_state.cc, replaced_painter.cc and view_painter.cc. Copyright The Chromium
  Authors and others, see licences/blink-apple.txt. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.
  What is different here:
  - the page is drawn once as a whole: nothing is kept for the next time, and nothing is left out because it is outside
    of the window;
  - boxes are in one piece, never spread over several pages or columns;
  - scrollbars are in blink.scrollbar; no links for printing, no colours forced by the system;
  - filters and MathML are not there yet. }
unit blink.fragment_painter;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.layout_object, blink.image_resource, blink.layout_result, blink.paint_artifact;

{ Fragment is that of all of View }
procedure PaintPage(View: TLayoutView; Fragment: TPhysicalBoxFragment; Images: TImageLoader; Artifact: TPaintArtifact;
  IsWindow: Boolean = False);

var
  { it blinks: this is set while it is not to be seen }
  IsCaretHidden: Boolean;

implementation

uses
  Math, blink.block_node, gfx.geometry, gfx.transform, skia.blend_mode, cc.paint_op_buffer, blink.background_geometry,
  blink.box_border_painter, blink.box_painter, blink.box_decoration_painter, blink.color, blink.computed_style,
  blink.css_value, blink.css_value_keywords, blink.autofocus, blink.dom, blink.shadow_elements, blink.style_color,
  blink.fill_layer, blink.form_state, blink.qualified_name, blink.font_metrics, blink.graphics_context,
  blink.layout_geometry, blink.layout_style, blink.layout_unit, blink.local_frame, blink.nine_piece_image_painter,
  blink.outline_painter,
  blink.paint_layer, blink.paint_property_builder, blink.paint_property_nodes, blink.computed_style_constants,
  blink.replaced_painter, blink.scrollable_overflow, blink.svg_layout, blink.svg_layout_data, blink.svg_painter,
  blink.range, blink.scrollbar, blink.selection, blink.text_direction, blink.text_painter, blink.text_places,
  blink.theme_painter, blink.visual_overflow;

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
    { the block with the caret of a page that can be written in, or nil, and the place of the caret }
    FCaretBox: TLayoutObject;
    FCaretPlace: TBoundary;
    procedure StartItem;
    function BeginItem(const VisualRect: TRect): Boolean;
    procedure EndItem(const VisualRect: TRect; Kind: TPaintItemKind = kOrdinaryItem);
    procedure PaintTextMask(const MaskRect: TRect);
    procedure PaintSVGMask(Url: TCSSValue; const Box: TRectF; Zoom: Single; Composite: TSkBlendMode;
      AppliesType: Boolean);
    procedure SetViewportFor(Box: TLayoutObject; Style: TComputedStyle);

    procedure Paint(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
    procedure PaintInPhase(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
    procedure PaintObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
    procedure RecordScrollHitTest(Data: TObjectPaint);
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
    procedure PaintScrollbarsOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure PaintResizerOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure PaintOutlineOf(const Rects: TOutlineRects; Style: TComputedStyle);

    function WholePage(Fragment: TPhysicalBoxFragment): TRect;
    function StateOfRootBackground: TPropertyState;
    function HasOwnRootState: Boolean;
    procedure PaintViewBackground(Fragment: TPhysicalBoxFragment);
    function StartsChunk(Layer: TPaintLayer; Data: TObjectPaint): Boolean;
    procedure PaintLayer(Layer: TPaintLayer);
    procedure PaintLayerInPhase(Layer: TPaintLayer; Phase: TPaintPhase);
    procedure PaintLayerInSVG(Layer: TPaintLayer; Artifact: TPaintArtifact);
    procedure PaintMask(Data: TObjectPaint);
    procedure RecordWindow;
  end;

{ inside of a box the phase is the ordinary one again }
function ForDescendants(Phase: TPaintPhase): TPaintPhase;
begin
  case Phase of
    kDescendantBlockBackgroundsPhase: Result := kBlockBackgroundPhase;
    kDescendantOutlinesPhase: Result := kOutlinePhase;
  else
    Result := Phase;
  end;
end;

{ then it is drawn by its layer, and not by the box around it }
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
  { such as an empty cell whose borders are hidden }
  if Fragment.IsHiddenForPaint then
    Exit(False);
  { cells of a row that is hidden can be visible, and show its background }
  Result := (Fragment.Style.Visibility = Kw.kVisible)
    or (Fragment.Style.Display in [TDisplay.kTableRowGroup, TDisplay.kTableRow, TDisplay.kTableColumn,
      TDisplay.kTableColumnGroup]);
end;

{ is there something to scroll in it? }
function HasScroll(Data: TObjectPaint): Boolean;
begin
  Result := (Data.Contents.Transform <> Data.State.Transform) and (Data.Contents.Transform.Scroll <> nil);
end;

{ --- items }

{ an item that may be anywhere }
procedure TPagePainter.StartItem;
begin
  { items are never within each other }
  Assert(FContext = nil);
  { all that draws a box goes to this recorder until the end }
  FContext := FArtifact.BeginItem;
  FDecorations.Context := FContext;
end;

{ VisualRect: the item draws nothing outside of it. False if that is too far from the window: then the item is left out,
  and there is no EndItem. On a long page nearly everything is,
    so nothing should be made ready for an item before this. }
function TPagePainter.BeginItem(const VisualRect: TRect): Boolean;
begin
  Result := FArtifact.IsNear(VisualRect);
  if Result then StartItem;
end;

procedure TPagePainter.EndItem(const VisualRect: TRect; Kind: TPaintItemKind);
begin
  FContext := nil;
  FDecorations.Context := nil;
  FArtifact.EndItem(VisualRect, kNoRasterOutset, Kind);
end;

{ the letters that a background shows through, in their place }
procedure TPagePainter.PaintTextMask(const MaskRect: TRect);
var
  Item: TFragmentItem;
begin
  { of a whole block }
  if FMaskItem < 0 then
    PaintObject(FMaskBox, kTextClipPhase, FMaskOffset)
  { of an inline box: only what stands in it }
  else
  begin
    Item := FMaskBox.Items.Items[FMaskItem];
    PaintItems(FMaskBox, FMaskItem + 1, FMaskItem + Item.DescendantsCount, kTextClipPhase, FMaskOffset,
      Item.Rect.Offset);
  end;
end;

{ a mask element of an svg, used for a box }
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
  { only a fixed background needs to know }
  if not HasWord(Style.BackgroundAttachment, Kw.kFixed) then
    Exit;
  { with a transform around it, fixed means the same as scroll }
  while Box <> nil do
  begin
    if Box.IsBox and Box.Style.HasTransform then
      Exit;
    Box := Box.Parent;
  end;
  { how the window lies in the space that is being drawn in }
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
    { it stands among the letters, so it is drawn with them }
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
  { pictures and an svg have their own way }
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
  { the state that was there is put back at the end }
  Before := FArtifact.State;
  { a box that is moved a little for sharp edges has its own transform, even without a layer }
  if Data.HasOffsetTranslation and (Data.Layer = nil) then
  begin
    Own := Before;
    Own.Transform := Data.State.Transform;
    FArtifact.State := Own;
  end;
  Own := FArtifact.State;
  { the background can be on the box itself, or move with what it contains }
  if Phase in [kBlockBackgroundPhase, kSelfBlockBackgroundPhase] then
  begin
    { the root has a transform or an effect, so its background goes with it }
    if (Fragment.LayoutObject = FView) and HasOwnRootState then
    begin
      InBorderBox := False;
      InContents := True;
    end
    else
      FDecorations.LocateBackground(Fragment, InBorderBox, InContents);
    FDecorations.SkipsBackground := not InBorderBox;
    PaintObject(Fragment, kSelfBlockBackgroundPhase, Data.PaintOffset);
    { even without a background there, the place has to be known for scrolling }
    if InContents or HasScroll(Data) and ((Fragment.LayoutObject = FView) or ScrollsOverflow(Fragment)) then
    begin
      FArtifact.State := Data.Contents;
      FDecorations.SkipsBackground := not InContents;
      FDecorations.IsInContents := True;
      PaintObject(Fragment, kSelfBlockBackgroundPhase, Data.PaintOffset);
      FDecorations.IsInContents := False;
      FArtifact.State := Own;
    end;
    FDecorations.SkipsBackground := False;
  end;
  if not (Phase in [kSelfBlockBackgroundPhase, kSelfOutlinePhase]) then
  begin
    { what it contains may be clipped and scrolled }
    FArtifact.State := Data.Contents;
    case Phase of
      kBlockBackgroundPhase: PaintObject(Fragment, kDescendantBlockBackgroundsPhase, Data.ContentsOffset);
      kOutlinePhase: PaintObject(Fragment, kDescendantOutlinesPhase, Data.ContentsOffset);
    else
      PaintObject(Fragment, Phase, Data.ContentsOffset);
    end;
    FArtifact.State := Own;
  end;
  { over the text }
  if Phase = kForegroundPhase then
    if (FCaretBox <> nil) and (Fragment.LayoutObject = FCaretBox) then
    begin
      { this one stands in the text itself, and is scrolled with it }
      FArtifact.State := Data.Contents;
      PaintCaretOf(Fragment, Data.ContentsOffset);
      FArtifact.State := Own;
    end
    else
      PaintCaretOf(Fragment, Data.PaintOffset);
  { a layer does it itself, after all that is in it }
  if (Phase = kForegroundPhase) and not HasOwnLayer(Fragment) then
  begin
    PaintScrollbarsOf(Fragment, Data.PaintOffset);
    PaintResizerOf(Fragment, Data.PaintOffset);
  end;
  { the outline is over everything, and is not clipped }
  if Phase in [kOutlinePhase, kSelfOutlinePhase] then
    PaintObject(Fragment, kSelfOutlinePhase, Data.PaintOffset);
  FArtifact.State := Before;
end;

procedure TPagePainter.PaintObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase; const Offset: TPhysicalOffset);
var
  IsShown: Boolean;
  Shown: TRect;
  Rects: TOutlineRects;
begin
  IsShown := IsVisible(Fragment);
  { the box only, without its children }
  if Phase = kSelfBlockBackgroundPhase then
  begin
    if IsShown then
      PaintDecorations(Fragment, Offset);
    Exit;
  end;
  { then its children, in lines or as blocks }
  if Phase <> kSelfOutlinePhase then
  begin
    { floats have a phase of their own }
    if Phase <> kFloatPhase then
      { a box has either lines or blocks in it }
      if Fragment.Items <> nil then
        PaintLines(Fragment, Phase, Offset)
      else if not Fragment.IsInlineFormattingContext then
        PaintBlockChildren(Fragment, Phase, Offset);
    if (Phase in [kFloatPhase, kTextClipPhase]) and Fragment.HasFloatingDescendantsForPaint then
      PaintFloats(Fragment, Phase);
  end;
  { hidden boxes can have children that are seen, so they come first }
  if not IsShown then
    Exit;
  { collapsed borders belong to the table, and lie over the backgrounds of its cells }
  if (Phase = kDescendantBlockBackgroundsPhase) and Fragment.IsTable and Fragment.HasCollapsedBorders then
  begin
    Shown := BoxVisualRect(TPhysicalRect.Create(Offset, Fragment.Size), Fragment.Style);
    if BeginItem(Shown) then
    begin
      FDecorations.PaintCollapsedBorders(Fragment, Offset);
      EndItem(Shown);
    end;
  end;
  if (Phase in [kOutlinePhase, kSelfOutlinePhase]) and Fragment.Style.HasOutline then
  begin
    Rects := nil;
    { with auto it goes round the children that stick out as well }
    AddOutlineRects(Rects, Fragment, Offset, Fragment.Style.OutlineStyleIsAuto);
    PaintOutlineOf(Rects, Fragment.Style);
  end;
end;

procedure TPagePainter.PaintDecorations(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Rect, Visible: TPhysicalRect;
  Shown, Whole: TRect;
  Data: TObjectPaint;
begin
  { what was worked out for this box before the drawing }
  Data := PaintOf(Fragment.LayoutObject);
  { the background of the page follows other rules }
  if Fragment.LayoutObject = FView then
  begin
    if not FDecorations.SkipsBackground then
      PaintViewBackground(Fragment)
    else if FDecorations.IsInContents then
      FArtifact.RecordHitTest(WholePage(Fragment), IsClickedThrough(Fragment.Style));
    if not FDecorations.IsInContents and HasScroll(Data) then
      RecordScrollHitTest(Data);
    Exit;
  end;
  Rect := TPhysicalRect.Create(Offset, Fragment.Size);
  { needed if the background is clipped to the letters }
  FMaskBox := Fragment;
  FMaskItem := -1;
  FMaskOffset := Offset;
  { this part moves with the content, so it is as large as all of it }
  if FDecorations.IsInContents then
  begin
    Rect := ScrollableOverflowOf(Fragment) + Data.ContentsOffset;
    Rect.Expand(Fragment.Border);
    { what can be scrolled to, within the border }
    Visible := TPhysicalRect.Create(Offset, Fragment.Size);
    Visible.Contract(Fragment.Border);
    Shown := ToPixelSnappedRect(Visible);
    Visible.Size := ScrolledAreaOf(Fragment).Size;
    Whole := ToPixelSnappedRect(Visible);
    { never smaller than what is seen of the box }
    Shown.Width := Max(Shown.Width, Whole.Width);
    Shown.Height := Max(Shown.Height, Whole.Height);
  end
  else
    Shown := BoxVisualRect(Rect, Fragment.Style);
  if FDecorations.NeedsPaint(Fragment) and not (FDecorations.IsInContents and FDecorations.SkipsBackground) then
  begin
    { where the window is, for a fixed background }
    SetViewportFor(Fragment.LayoutObject, Fragment.Style);
    if BeginItem(Shown) then
    begin
      FDecorations.Paint(Fragment, Rect);
      EndItem(Shown, kBackgroundItem);
    end;
  end;
  { rows and groups of a table are not hit, only cells }
  if not (Fragment.IsTablePart and not Fragment.IsTable and not Fragment.LayoutObject.IsTableCell) then
    FArtifact.RecordHitTest(ToPixelSnappedRect(Rect), IsClickedThrough(Fragment.Style));
  { the wheel has to know where the box is, even if nothing is drawn }
  if not FDecorations.IsInContents and HasScroll(Data) then
    RecordScrollHitTest(Data);
end;

{ where the wheel of a mouse scrolls it }
procedure TPagePainter.RecordScrollHitTest(Data: TObjectPaint);
begin
  if IsVisible(Data.Fragment) then
    FArtifact.RecordScrollHitTest(Data.Contents.Transform, BoxVisualRect(TPhysicalRect.Create(Data.PaintOffset,
      Data.Fragment.Size), Data.Fragment.Style), IsClickedThrough(Data.Fragment.Style));
end;

procedure TPagePainter.PaintReplacedObject(Fragment: TPhysicalBoxFragment; Phase: TPaintPhase);
var
  Data: TObjectPaint;
  Before, Own: TPropertyState;
  VisualRect: TRect;
  Rects: TOutlineRects;
begin
  { a hidden svg can still have parts that are visible }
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
  { it has a background and an outline as any box, and its picture is the foreground }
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
      { nothing of an empty one is seen }
      if not ToPixelSnappedRect(TPhysicalRect.Create(Data.PaintOffset, Fragment.Size)).IsEmpty then
      begin
        FArtifact.State := Data.Contents;
        FSVG.PaintRoot(Fragment.LayoutObject);
      end;
    end
    { a picture that is not there yet is not drawn }
    else if NeedsPaintReplaced(Fragment, FImages, Data.PaintOffset, VisualRect) then
    begin
      FArtifact.State := Data.Contents;
      if BeginItem(VisualRect) then
      begin
        PaintReplaced(FContext, Fragment, FImages, Data.PaintOffset);
        EndItem(VisualRect);
      end;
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
    { floats come in their own phase }
    if Child.IsFloating then
      Continue;
    { one with a layer is drawn by that }
    if not HasOwnLayer(Child) then
      Paint(Child, ForDescendants(Phase))
    { but letters are needed wherever they are }
    else if Phase = kTextClipPhase then
      PaintObject(Child, Phase, Offset + Fragment.Children[I].Offset);
  end;
end;

{ in a field that has the focus, unless something is marked in it }
procedure TPagePainter.PaintCaretOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
const
  kWidth = 1;
var
  Style: TComputedStyle;
  Host: TElement;
  Caret, Line: TPhysicalRect;
  Room, X: TLayoutUnit;
  Metrics: TFontMetrics;
  Color: TColor;
  Before, Own: TPropertyState;
  Place: TBoundary;
  Index, First: LongInt;
  Distance: Single;
begin
  if (FCaretBox <> nil) and (Fragment.LayoutObject = FCaretBox) then
  begin
    if IsCaretHidden or not Fragment.Style.IsHorizontalWritingMode or
      (Fragment.Style.Visibility <> Kw.kVisible) then
      Exit;
    Host := nil;
    Style := Fragment.Style;
  end
  { else only the inner part of a text field has one }
  else if not (Fragment.LayoutObject.Node is TElement) or
    (ShadowPartOf(Fragment.LayoutObject.Node) <> TShadowPart.kInnerEditor) then
    Exit
  else
  begin
    Host := TElement(Fragment.LayoutObject.Node).ShadowHost;
    Style := Fragment.Style;
    { upright writing is not done yet }
    if IsCaretHidden or not ShowsCaret(Host) or (Style.Visibility <> Kw.kVisible) or
      not Style.IsHorizontalWritingMode then
      Exit;
  end;
  Caret.Width := LayoutUnit(kWidth);
  Place := Default(TBoundary);
  if Host = nil then
    Place := FCaretPlace
  else if Host is TTextControl then
  begin
    if TTextControl(Host).SelectionStart <> TTextControl(Host).SelectionEnd then
      Exit;
    Place := FieldPlace(TTextControl(Host), CaretOffset(TTextControl(Host)));
  end;
  { with text in it, it stands at one of the letters }
  if (Fragment.Items <> nil) and (Length(Fragment.Items.Items) > 1) and (Place.Node <> nil) and
    FindCaretItem(Fragment.Items, Place, Index, Distance) then
  begin
    { the line that it is in }
    First := Index;
    while (First > 0) and (Fragment.Items.Items[First].ItemType <> TFragmentItemType.kLine) do
      Dec(First);
    Line := Fragment.Items.Items[First].Rect;
    Caret := Fragment.Items.Items[Index].Rect;
    Caret.Left := Caret.Left + LayoutUnit(Distance);
    Caret.Width := LayoutUnit(kWidth);
    { it must not leave the field on the side where the text ends }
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
    { on a computer without any fonts }
    if Style.Font.PrimaryFont = nil then
      Exit;
    Metrics := Style.Font.PrimaryFont.FontMetrics;
    Room := Fragment.Size.Width - Caret.Width;
    X := LayoutUnit(0);
    if Style.GetDirection = TTextDirection.kRtl then
      X := Room;
    { the empty line starts where text-align puts it }
    case Style.TextAlign of
      Kw.kCenter, Kw.kWebkitCenter: X := Fragment.Size.Width / 2;
      Kw.kRight, Kw.kWebkitRight: X := Room;
      Kw.kLeft, Kw.kWebkitLeft: X := LayoutUnit(0);
      Kw.kEnd: X := Room - X;
    end;
    Caret.Left := MinLayoutUnit(X, Room);
    Caret.Height := LayoutUnit(Metrics.Height);
    { in the middle of the height of a line }
    Caret.Top := (Style.ComputedLineHeight - Caret.Height) / 2;
    if Host = nil then
    begin
      { the inner part of a field has neither of them }
      Caret.Left := Caret.Left + Fragment.Border.Left + Fragment.Padding.Left;
      Caret.Top := Caret.Top + Fragment.Border.Top + Fragment.Padding.Top;
    end;
  end;
  Caret := Caret + Offset;
  { it blinks, so it has a layer of its own }
  Before := FArtifact.State;
  Own := Before;
  Own.Effect := FArtifact.Trees.Own(TEffectNode.Create(Before.Effect, Before.Transform, nil));
  { only then has Chromium a layer for it, so the result is the same }
  if HasScroll(PaintOf(FView)) then
    Own.Effect.Reasons := [kWillChangeOpacityReason];
  FArtifact.State := Own;
  StartItem;
  { caret-color: auto is the colour of the text }
  Color := Style.CurrentColor;
  if not IsWordValue(Style.CaretColor, Kw.kAuto) then
    Color := ResolveColor(Style.CaretColor, Color);
  FContext.FillRect(ToPixelSnappedRect(Caret), Color);
  EndItem(ToPixelSnappedRect(Caret));
  FArtifact.State := Before;
end;

{ over all that scrolls below them }
procedure TPagePainter.PaintScrollbarsOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Place: TRectF;
  Pixels: TRect;
  IsHorizontal: Boolean;
begin
  if not HasScrollbars(Fragment) then
    Exit;
  Place := TRectF.Create(ToPixelSnappedRect(TPhysicalRect.Create(Offset, Fragment.Size)));
  { Each says exactly where it is. If it were said to be anywhere in the box, tiles as large as the whole window would be
    made for it with each step of scrolling. }
  for IsHorizontal := False to True do
    if ScrollbarPixels(Fragment, Place, IsHorizontal, Pixels) and BeginItem(Pixels) then
    begin
      PaintScrollbar(FContext, Fragment, Place, IsHorizontal);
      EndItem(Pixels);
    end;
end;

{ the corner to pull at. It lies above what the box contains }
procedure TPagePainter.PaintResizerOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Corner: TRect;
begin
  { only a box that scrolls can be resized, and no pseudo-element }
  if (Fragment.Style.Resize = Kw.kNone) or (Fragment.Style.StyleType <> kPseudoIdNone)
    or not Fragment.Style.IsScrollContainer or (Fragment.Style.Visibility <> Kw.kVisible) then
    Exit;
  Corner := ResizerCorner(Fragment, Offset);
  if not BeginItem(Corner) then Exit;
  PaintResizer(FContext, Corner, IsResizerOnLeft(Fragment.Style));
  EndItem(Corner);
end;

procedure TPagePainter.PaintOutlineOf(const Rects: TOutlineRects; Style: TComputedStyle);
var
  VisualRect: TRect;
begin
  { there may be nothing to go round }
  if (Rects = nil) or not OutlineVisualRect(Rects, Style, VisualRect) then
    Exit;
  if not BeginItem(VisualRect) then Exit;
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
  { lines are part of what is in the box }
  Phase := ForDescendants(Phase);
  I := 0;
  if Phase in [kBlockBackgroundPhase, kDescendantBlockBackgroundsPhase] then
  begin
    { only blocks that are in an inline }
    while I <= High(Items.Items) do
    begin
      Item := Items.Items[I];
      Inc(I);
      { a line that is not made for a block has no background to draw now }
      if Item.Line <> nil then
      begin
        { on to the next line }
        if not Item.Line.IsBlockInInline then
          Inc(I, Item.DescendantsCount - 1);
      end
      else if Item.Box <> nil then
        { a layer: left out with all that is in it }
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
    { one line after the other }
    if Item.ItemType = TFragmentItemType.kLine then
    begin
      { only the first line can have a style of its own }
      if (Phase = kForegroundPhase) and (Item.Line.StyleVariant = TStyleVariant.kFirstLine) then
        PaintLineBackground(Container, Item, Offset);
      PaintItems(Container, I + 1, I + Item.DescendantsCount, Phase, Offset, Item.Rect.Offset);
    end
    { the mark of a list may stand beside the lines }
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
  Shown: TRect;
begin
  Style := Line.Line.Style;
  { without ::first-line it has the style of the block }
  if (Style = Container.LayoutObject.Style) or (Style.Visibility <> Kw.kVisible) then
    Exit;
  { as high as the letters, not as the line }
  Text := Style.Font.PrimaryFont.FontMetrics.GetFontHeight(Style.GetFontBaseline);
  Piece := Default(TInlinePiece);
  Piece.Style := Style;
  Piece.Border := Container.Border;
  Piece.Padding := Container.Padding;
  Piece.Sides := kAllSides;
  Piece.Rect.Offset := Offset + Line.Rect.Offset;
  { around the base line }
  if Style.IsHorizontalWritingMode then
  begin
    Piece.Rect.Top := Piece.Rect.Top + Line.Line.Metrics.Ascent - Text.Ascent;
    Piece.Rect.Size := TPhysicalSize.Create(Line.Rect.Width, Text.LineHeight);
  end
  { upright, the base line is counted from the right }
  else
  begin
    Piece.Rect.Left := Piece.Rect.Left + Line.Rect.Width - Line.Line.Metrics.Ascent - Text.Descent;
    Piece.Rect.Size := TPhysicalSize.Create(Text.LineHeight, Line.Rect.Height);
  end;
  SetViewportFor(Container.LayoutObject, Style);
  FMaskBox := Container;
  FMaskItem := -1;
  FMaskOffset := Offset;
  Shown := BoxVisualRect(Piece.Rect, Style);
  if not BeginItem(Shown) then Exit;
  FDecorations.PaintInline(Piece);
  EndItem(Shown, kBackgroundItem);
end;

{ Offset: of Container. ParentOffset: of the line or the inline box around these, within Container }
procedure TPagePainter.PaintItems(Container: TPhysicalBoxFragment; First, Next: LongInt; Phase: TPaintPhase;
  const Offset, ParentOffset: TPhysicalOffset);
var
  Item: TFragmentItem;
  Rect: TPhysicalRect;
  Shown: TRect;
begin
  { the items within one follow it directly, and are skipped with it }
  while First < Next do
  begin
    Item := Container.Items.Items[First];
    case Item.ItemType of
      TFragmentItemType.kText:
        if not Item.IsHiddenForPaint and (Phase in [kForegroundPhase, kTextClipPhase]) and IsTextVisible(Item) then
        begin
          Rect := TextRectOf(Item, ParentOffset, Offset);
          { for a mask only the shape counts }
          if Phase = kTextClipPhase then
            PaintText(FContext, Container, First, Rect, Offset, True)
          else
          begin
            { normally the box around it has said this, but a text can differ }
            if (Item.Style.PointerEvents = Kw.kNone) or FArtifact.IsClickedThrough then
              FArtifact.RecordHitTest(ToPixelSnappedRect(Rect), IsClickedThrough(Item.Style));
            Shown := TextVisualRect(Container, First, Rect);
            if BeginItem(Shown) then
            begin
              PaintText(FContext, Container, First, Rect, Offset, False);
              EndItem(Shown);
            end;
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
  { floats are drawn in their own phase }
  if HasOwnLayer(Item.Box) and (Phase <> kTextClipPhase) or Item.Box.IsFloating then
    Exit;
  if Item.Box.BoxType = TBoxType.kInlineBox then
    PaintInlineBox(Container, Index, Phase, Offset)
  { one that is drawn as a whole gets the phase as it is }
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
  { the background of an inline box is drawn with the text, not before }
  if Phase = kForegroundPhase then
    PaintInlineDecorations(Container, Index, Offset);
  { it has no part in the backgrounds of blocks }
  if Phase = kSelfBlockBackgroundPhase then
    Exit;
  if Phase <> kSelfOutlinePhase then
  begin
    if Phase <> kFloatPhase then
      PaintItems(Container, Index + 1, Index + Item.DescendantsCount, ForDescendants(Phase), Offset,
        Item.Rect.Offset);
    { floats that were written within it }
    if (Phase in [kFloatPhase, kTextClipPhase]) and Item.Box.HasFloatingDescendantsForPaint then
      PaintFloatingItems(Container, Index + 1, Index + Item.DescendantsCount, Phase);
  end;
  if (Phase in [kOutlinePhase, kSelfOutlinePhase]) and IsVisible(Item.Box) and Item.Style.HasOutline then
    PaintInlineOutline(Container, Index, Offset);
end;

{ one piece of an inline that is broken over several lines }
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
  { only the first and the last piece have a border at the end }
  Result.Sides := SidesOf(Item.Box);
  { its background goes on from one line to the next }
  Before := LayoutUnit(0);
  After := LayoutUnit(0);
  Result.HasOthers := False;
  { how long the pieces before and after are, taken together }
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
  { with clone each piece is a box of its own }
  Result.HasOthers := Result.HasOthers and (Style.BoxDecorationBreak <> Kw.kClone);
  Result.BorderStrip := StripFrom(Result.Rect, Before);
  { written from right to left, the first piece is the one on the right }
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
  Shown: TRect;
begin
  Item := Container.Items.Items[Index];
  Style := Item.Style;
  { one hidden behind its own content needs none }
  if (Style.Visibility <> Kw.kVisible) or Item.Box.IsOpaque or not Style.HasBoxDecorationBackground then
    Exit;
  { PieceOf looks at all pieces of the block, so this comes first }
  Shown := BoxVisualRect(TPhysicalRect.Create(Offset + Item.Rect.Offset, Item.Box.Size), Style);
  if not FArtifact.IsNear(Shown) then Exit;
  Piece := PieceOf(Container, Index, Offset);
  SetViewportFor(Item.LayoutObject, Style);
  { for a background clipped to the letters }
  FMaskBox := Container;
  FMaskItem := Index;
  FMaskOffset := Offset;
  if not BeginItem(Shown) then Exit;
  FDecorations.PaintInline(Piece);
  EndItem(Shown, kBackgroundItem);
end;

{ around all pieces at once, and what stands in them }
procedure TPagePainter.PaintInlineOutline(Container: TPhysicalBoxFragment; Index: LongInt;
  const Offset: TPhysicalOffset);
begin
  { only once for all pieces }
  if IsFirstPiece(Container, Index) then
    PaintOutlineOf(OutlineRectsOfInline(Container, Index, Offset), Container.Items.Items[Index].Style);
end;

{ --- floats }

{ a float is drawn as a whole, from the first phase to the last }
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
  { floats are clipped and scrolled with the box that they are in }
  Before := FArtifact.State;
  if FContext = nil then
  begin
    Data := PaintOf(Fragment.LayoutObject);
    if (Data <> nil) and Fragment.LayoutObject.IsBox then
      FArtifact.State := Data.Contents;
  end;
  for I := 0 to High(Fragment.Children) do
  begin
    { a layer is drawn elsewhere }
    if not Fragment.Children[I].Fragment.IsBox or HasOwnLayer(Fragment.Children[I].Fragment) then
      Continue;
    Child := TPhysicalBoxFragment(Fragment.Children[I].Fragment);
    if Child.IsFloating then
      Paint(Child, PhaseOfFloat(Phase))
    { what is drawn as a whole does its own floats }
    else if Child.IsPaintedAtomically or not Child.HasFloatingDescendantsForPaint then
      Continue
    { it clips, so its own state has to be set }
    else if Child.LayoutObject.HasNonVisibleOverflow then
      Paint(Child, Phase)
    else
      { no need to stop at this box, only what is in it counts }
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
    { these go through all items, also those within others }
    if Item.Box = nil then
      Continue;
    { with all that is in it }
    if HasOwnLayer(Item.Box) then
      Inc(First, Item.DescendantsCount - 1)
    else if Item.Box.IsFloating then
      Paint(Item.Box, PhaseOfFloat(Phase))
    else if Item.Box.IsBlockInInline and Item.Box.HasFloatingDescendantsForPaint then
      Paint(Item.Box, Phase);
  end;
end;

{ --- the background of the page }

{ all that can be scrolled to, and at least the window }
function TPagePainter.WholePage(Fragment: TPhysicalBoxFragment): TRect;
var
  R: TPhysicalRect;
begin
  R := TPhysicalRect.Create(LayoutUnit(0), LayoutUnit(0), LayoutUnit(FView.WindowWidth),
    LayoutUnit(FView.WindowHeight));
  if FDecorations.IsInContents and HasScroll(PaintOf(FView)) then
    R.Unite(ScrollableOverflowOf(Fragment) + PaintOf(FView).ContentsOffset);
  Result := ToPixelSnappedRect(R);
end;

{ if the root element is moved, or half transparent, then so is its background }
function TPagePainter.StateOfRootBackground: TPropertyState;
var
  Root: TLayoutObject;
begin
  Result := PaintOf(FView).Contents;
  Root := nil;
  if FView.Document.DocumentElement <> nil then
    Root := LayoutObjectOf(FView.Document.DocumentElement);
  if (Root = nil) or not Root.IsBox or (PaintOf(Root) = nil) or (PaintOf(Root).Fragment = nil)
    or not FView.Style.HasBackground then
    Exit;
  Result := PaintOf(Root).State;
  Result.Transform := PaintOf(Root).TransformBefore;
end;

{ then the background is not simply that of the window }
function TPagePainter.HasOwnRootState: Boolean;
begin
  Result := StateOfRootBackground <> PaintOf(FView).Contents;
end;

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
  Window := WholePage(Fragment);
  RootBox := nil;
  RootData := nil;
  { the background of the page depends on the box of the root element }
  if FView.Document.DocumentElement <> nil then
    RootBox := LayoutObjectOf(FView.Document.DocumentElement);
  if (RootBox <> nil) and RootBox.IsBox then
    RootData := PaintOf(RootBox);
  Before := FArtifact.State;
  Own := ViewData.Contents;
  HasBackdrop := FDecorations.IsInContents and HasOwnRootState;
  HasOwnEffect := False;
  { behind a root that is moved or transparent there is still the plain colour }
  if HasBackdrop then
  begin
    Own := StateOfRootBackground;
    HasOwnEffect := Own.Effect <> ViewData.Contents.Effect;
    FArtifact.State := ViewData.Contents;
    StartItem;
    FContext.FillRect(Window, Base);
    EndItem(Window, kBackgroundItem);
  end;
  if FDecorations.IsInContents then
    FArtifact.State := Own;
  { what will be filled }
  Where := Window;
  { no root element was laid out: only the plain colour is left }
  if (RootData = nil) or (RootData.Fragment = nil) then
  begin
    StartItem;
    FContext.FillRect(Window, Base);
    EndItem(Window, kBackgroundItem);
    if FDecorations.IsInContents then
      FArtifact.RecordHitTest(Window, IsClickedThrough(Style));
    FArtifact.State := Before;
    Exit;
  end;
  { the root is moved, so the window has to be found in its space }
  if Own.Transform <> ViewData.Contents.Transform then
  begin
    if SourceToDestinationProjection(ViewData.Contents.Transform, Own.Transform, M) then
      Where := gfx.geometry.ToEnclosingRect(M.MapRect(TRectF.Create(Window)))
    else
      { it was turned so that it cannot be seen }
      Where := TRect.Create(0, 0, 0, 0);
    ImageOffset := TPhysicalOffset.Create(LayoutUnit(Where.X), LayoutUnit(Where.Y));
  end
  else
    { a picture starts at the root element and not at the window }
    ImageOffset := -RootData.PaintOffset;
  if Where.IsEmpty then
  begin
    FArtifact.State := Before;
    Exit;
  end;
  { the style of the page has been taken from the root or from body }
  Color := BackgroundColorOf(Style);
  Background := TBoxBackground.Create(nil, Style, TBackgroundContext.Create(Style, RootData.Fragment.Border,
    RootData.Fragment.Padding));
  Background.Layers := FDecorations.LayersOf(Style);
  { blending must not reach what is below the page }
  IsSeparate := NeedOwnLayer(Background.Layers, Last);
  if HasOwnEffect then
    IsSeparate := True
  else if Color.IsOpaque then
    { an opaque colour hides everything below, so there is nothing to keep apart }
    IsSeparate := False;
  SetViewportFor(FView, Style);
  Background.Geometry.IsView := True;
  { sizes in percent are those of the root element }
  Background.Geometry.PositioningStyle := RootBox.Style;
  Background.Geometry.PositioningSize := RootData.Fragment.Size;
  Background.Geometry.ElementOffset := ImageOffset;
  Background.Geometry.HasViewport := FDecorations.HasViewport;
  Background.Geometry.Viewport := FDecorations.Viewport;
  StartItem;
  Background.Context := FContext;
  if IsSeparate and not HasOwnEffect then
  begin
    FContext.FillRect(Where, Base);
    FContext.BeginLayer(Single(1));
  end;
  if IsSeparate then
  begin
    { it replaces what is in the new layer }
    if not Color.IsFullyTransparent then
      FContext.FillRect(Where, Color, kSkBlendSrc);
  end
  { one rectangle is enough for both colours }
  else
    FContext.FillRect(Where, Base.Blend(Color));
  { from the back to the front }
  for I := Last downto 0 do
    Background.PaintLayer(Background.Layers[I], TPhysicalRect.EnclosingRect(TRectF.Create(Where)));
  if IsSeparate and not HasOwnEffect then
    FContext.EndLayer;
  { the colour behind it was drawn everywhere }
  if HasBackdrop then
    Where.Union(Window);
  EndItem(Where, kBackgroundItem);
  if FDecorations.IsInContents then
    FArtifact.RecordHitTest(Window, IsClickedThrough(Style));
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
  { the layer of an inline box: each of its pieces }
  else if Data.Container <> nil then
    for I := 0 to High(Data.Container.Items.Items) do
    begin
      Item := Data.Container.Items.Items[I];
      if (Item.LayoutObject = Layer.LayoutObject) and (Item.Box <> nil) then
        PaintInlineBox(Data.Container, I, Phase, Data.PaintOffset);
    end;
end;

{ has the layer, without those in it, anything that visibility leaves? }
function HasVisibleContent(AnObject: TLayoutObject): Boolean;
var
  Child: TLayoutObject;
begin
  { a filter can make something out of nothing }
  if (AnObject.Style.Visibility = Kw.kVisible) or (AnObject.PaintData <> nil) and (PaintOf(AnObject).Filter <> nil)
    and PaintOf(AnObject).Filter.HasReferenceFilter then
    Exit(True);
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    { letters follow the box around them, and layers look for themselves }
    if not Child.IsText and not ((Child.PaintData <> nil) and (PaintOf(Child).Layer <> nil))
      and HasVisibleContent(Child) then
      Exit(True);
    Child := Child.NextSibling;
  end;
  Result := False;
end;

{ where the box itself is to be seen, but not what comes out of it }
function VisualRectOfLayer(Layer: TPaintLayer; Data: TObjectPaint): TRect;
var
  R: TPhysicalRect;
  Item: TFragmentItem;
begin
  if Data.Fragment <> nil then
    R := TPhysicalRect.Create(Default(TPhysicalOffset), Data.Fragment.Size)
  else
  begin
    { all pieces of an inline together }
    R := Default(TPhysicalRect);
    for Item in Data.Container.Items.Items do
      if Item.LayoutObject = Data.LayoutObject then
        R.Unite(Item.Rect);
  end;
  R.Offset := R.Offset + Data.PaintOffset;
  Result := BoxVisualRect(R, Layer.LayoutObject.Style);
  { a shadow or a blur reaches further }
  if Data.Filter <> nil then
    Result := Data.Filter.MapRect(Result);
end;

{ Chromium keeps what was drawn of some layers for the next time, and then they have chunks of their own }
function TPagePainter.StartsChunk(Layer: TPaintLayer; Data: TObjectPaint): Boolean;
const
  { a square of 100 pixels }
  kLittle = 10000;
var
  Box: TLayoutObject;
  Last: PPaintChunk;
  Own, Both: TRect;
begin
  Box := Layer.LayoutObject;
  { the root is always part of the first chunk }
  if (Box.Element <> nil) and (Box.Element = FView.Document.DocumentElement) then
    Exit(False);
  { one that is not in the order of z-index is drawn with its parent }
  if (Box.SVG = nil) and not Layer.IsStacked then
    Exit(False);
  if Layer.HasSeveralInside then
    Exit(True);
  if FArtifact.ChunkCount = 0 then
    Exit(False);
  { is it worth putting it together with the last one? }
  Last := FArtifact.Chunks[FArtifact.ChunkCount - 1];
  if (Last.State <> Data.State) or (IsClickedThrough(Box.Style) <> FArtifact.IsClickedThrough) then
    Exit(True);
  Own := VisualRectOfLayer(Layer, Data);
  Both := UnionRects(Last.Bounds, Own);
  { only if they do not cover much that is empty }
  Result := Both.Size.Area64 > kLittle + Last.Bounds.Size.Area64 + Own.Size.Area64;
end;

procedure TPagePainter.PaintLayer(Layer: TPaintLayer);
const
  { less is not to be seen }
  kLeastOpacity: Single = 0.0004;
var
  Style: TComputedStyle;
  Data: TObjectPaint;
  Own: TPropertyState;
  I, FirstChunk: LongInt;
  WasInvisible, HasContent, HasOwnChunks: Boolean;
begin
  Style := Layer.LayoutObject.Style;
  Data := PaintOf(Layer.LayoutObject);
  { it takes no part in the layout }
  if (Data.Fragment = nil) and (Data.Container = nil) then
    Exit;
  Own := Data.State;
  FArtifact.State := Own;
  { nothing to be seen, or too far from the window }
  HasContent := HasVisibleContent(Layer.LayoutObject) and (FArtifact.IsNear(VisualRectOfLayer(Layer, Data))
    or FArtifact.IsNear(gfx.geometry.ToEnclosingRect((VisualOverflowOfLayer(Layer) + Data.PaintOffset).ToRectF)));
  HasOwnChunks := HasContent and StartsChunk(Layer, Data);
  if HasOwnChunks then
    FArtifact.ForceNewChunk;
  FirstChunk := FArtifact.ChunkCount;
  { what is in an invisible one is invisible too }
  WasInvisible := FArtifact.IsInvisible;
  { with will-change it may be seen soon }
  if (Style.Opacity < kLeastOpacity) and not Style.HasBackdropFilter and not Style.HasWillChange('opacity') then
    FArtifact.IsInvisible := True;
  FArtifact.State := Own;
  if HasContent then
  begin
    { a filter that makes its own picture needs a chunk even if nothing is drawn }
    if (Data.Filter <> nil) and Data.Filter.HasReferenceFilter
      or (Data.Effect <> nil) and (Data.Effect.BackdropFilters <> nil)
      and Data.Effect.BackdropFilters.HasReferenceFilter then
      FArtifact.EnsureChunk;
    { at the very back: its own background }
    PaintLayerInPhase(Layer, kSelfBlockBackgroundPhase);
  end;
  { then the layers with a z-index below zero }
  for I := 0 to High(Layer.Negative) do
    PaintLayer(Layer.Negative[I]);
  FArtifact.State := Own;
  if HasContent then
  begin
    { now all that has no layer }
    PaintLayerInPhase(Layer, kDescendantBlockBackgroundsPhase);
    PaintLayerInPhase(Layer, kFloatPhase);
    PaintLayerInPhase(Layer, kForegroundPhase);
    PaintLayerInPhase(Layer, kDescendantOutlinesPhase);
  end;
  { over what is in it, but below the layers on top }
  if Style.HasOutline then
    PaintLayerInPhase(Layer, kSelfOutlinePhase);
  { layers without a z-index, and last those from zero up }
  for I := 0 to High(Layer.NormalFlow) do
    PaintLayer(Layer.NormalFlow[I]);
  for I := 0 to High(Layer.Positive) do
    PaintLayer(Layer.Positive[I]);
  { the corner to pull at must stay on top }
  if Data.Fragment <> nil then
  begin
    FArtifact.State := Own;
    PaintScrollbarsOf(Data.Fragment, Data.PaintOffset);
    PaintResizerOf(Data.Fragment, Data.PaintOffset);
  end;
  { the mask is drawn last, and takes away from everything above }
  if HasContent and (Data.Mask <> nil) then
    if (Layer.LayoutObject.SVG <> nil) and (Layer.LayoutObject.SVG.Kind = TSVGKind.kForeignObject) then
      FSVG.PaintMask(Layer.LayoutObject)
    else
      PaintMask(Data);
  if HasContent and (Data.ClipPathMask <> nil) then
    FSVG.PaintClipPathMask(Layer.LayoutObject);
  FArtifact.IsInvisible := WasInvisible;
  { the next one starts afresh too }
  if HasOwnChunks and (FArtifact.ChunkCount > FirstChunk) then
    FArtifact.ForceNewChunk;
end;

{ what lies on it and is not opaque lets nothing through }
procedure TPagePainter.PaintMask(Data: TObjectPaint);
var
  Own: TPropertyState;
  Rect: TPhysicalRect;
  Items: TFragmentItems;
  Piece: TInlinePiece;
  I: LongInt;

  { with a border made of a picture it can reach further }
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
  { the mask is a layer of its own that is multiplied with the rest }
  Own.Clip := Data.Mask.OutputClip;
  Own.Effect := Data.Mask;
  FArtifact.State := Own;
  FMasked := Data.LayoutObject;
  if Data.Fragment <> nil then
  begin
    Rect := TPhysicalRect.Create(Data.PaintOffset, Data.Fragment.Size);
    StartItem;
    FDecorations.PaintMask(Data.Fragment, Rect);
    Finish(Rect);
    Exit;
  end;
  { an inline box has a mask for each piece }
  Items := Data.Container.Items;
  for I := 0 to High(Items.Items) do
    if (Items.Items[I].LayoutObject = Data.LayoutObject) and (Items.Items[I].Box <> nil) then
    begin
      Piece := PieceOf(Data.Container, I, Data.PaintOffset);
      StartItem;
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
  { what was being drawn is kept for later }
  Outer := FArtifact;
  OuterContext := FContext;
  FArtifact := Artifact;
  FContext := nil;
  PaintLayer(Layer);
  FArtifact := Outer;
  FContext := OuterContext;
  FDecorations.Context := OuterContext;
end;

{ the last layer is the one that a phone moves over the page. It has nothing on it }
procedure TPagePainter.RecordWindow;
var
  Moved: TTransformNode;
begin
  Moved := PaintOf(FView).State.Transform.Parent;
  FArtifact.State := TPropertyState.Create(Moved, FArtifact.Trees.Root.Clip, FArtifact.Trees.Root.Effect);
  FArtifact.RecordScrollHitTest(Moved, TRect.Create(0, 0, FView.WindowWidth, FView.WindowHeight), True);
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
  { it has been here already }
  if PaintOf(View) <> nil then
    Exit;
  { it is laid out by itself, and gets its own layers }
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

procedure PaintPage(View: TLayoutView; Fragment: TPhysicalBoxFragment; Images: TImageLoader; Artifact: TPaintArtifact;
  IsWindow: Boolean);
var
  Layers: TPaintLayerTree;
  Painter: TPagePainter;
  Files: TFilesInPage;
begin
  Files := TFilesInPage.Create;
  Files.Trees := Artifact.Trees;
  Files.Images := Images;
  { pictures and uses of an svg can ask for another file while the properties are made }
  View.OnFileNeeded := Files.Prepare;
  Layers := TPaintLayerTree.Create(View, Fragment);
  try
    { transforms, clips and effects of all boxes }
    BuildPaintProperties(View, Images, Artifact.Trees, IsWindow);
    Painter := TPagePainter.Create;
    try
      Painter.FView := View;
      Painter.FImages := Images;
      Painter.FArtifact := Artifact;
      if IsWindow and (WindowOf(View.Document) <> nil) and
        not SeenCaret(WindowOf(View.Document), Painter.FCaretPlace, Painter.FCaretBox) then
        Painter.FCaretBox := nil;
      Painter.FDecorations := TBoxDecorationPainter.Create(Images);
      Painter.FDecorations.OnPaintText := Painter.PaintTextMask;
      Painter.FDecorations.OnPaintSVGMask := Painter.PaintSVGMask;
      Painter.FSVG := TSVGPainter.Create(Images, Artifact);
      Painter.FSVG.OnPaintLayer := Painter.PaintLayerInSVG;
      { far outside of the window nothing is drawn }
      if IsWindow then
        Artifact.CullTo(PaintOf(View).State);
      Painter.PaintLayer(Layers.Root);
      if IsWindow then
        Painter.RecordWindow;
      Artifact.Finish;
    finally
      Painter.FSVG.Free;
      Painter.FDecorations.Free;
      Painter.Free;
    end;
  { the view lives on, but the layers do not }
  finally
    View.OnFileNeeded := nil;
    Layers.Free;
    Files.Free;
  end;
end;

end.
