{ blink.replaced_painter - what stands in place of an element: pictures. After Chromium 150's
  core/paint/image_painter.cc and core/layout/layout_replaced.cc. Copyright The Chromium Authors and others, see
  licences/lgpl-2.txt. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later.
  What is different here: object-view-box, areas of image maps, videos and canvases are not there. }
unit blink.replaced_painter;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.image_resource, blink.layout_geometry, blink.layout_object, blink.layout_result,
  cc.paint_op_buffer;

{ of Box's content, which can be larger than its content box. Offset is that of Box }
function ReplacedContentRect(Fragment: TPhysicalBoxFragment; Images: TImageLoader; const Offset: TPhysicalOffset):
  TPhysicalRect;
{ is there anything? Then nothing is drawn outside of VisualRect }
function NeedsPaintReplaced(Fragment: TPhysicalBoxFragment; Images: TImageLoader; const Offset: TPhysicalOffset;
  out VisualRect: TRect): Boolean;
procedure PaintReplaced(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; Images: TImageLoader;
  const Offset: TPhysicalOffset);

implementation

uses
  skia.blend_mode, skia.rect, blink.box_painter, blink.color, blink.computed_style, blink.css_value,
  blink.css_value_keywords, blink.graphics_context, blink.image, blink.layout_style, blink.layout_unit,
  blink.length_functions, blink.style_image, blink.dom, blink.embedded_page, blink.html_canvas_element,
  blink.qualified_name, cc.paint_image;

type
  Kw = TCSSValueID;

{ the picture can come from an element or from the property content }
function ImageOf(Fragment: TPhysicalBoxFragment; Images: TImageLoader): TStyleImage;
var
  Box: TLayoutImage;
begin
  Box := TLayoutImage(Fragment.LayoutObject);
  if Box.Source <> nil then
    Result := TStyleImage.Create(Box.Source, Images)
  else
    Result := TStyleImage.OfResource(Box.Image);
end;

{ an img without an address, or one that does not get its picture }
{ the element, if the box is that of a <canvas>, or nil }
function CanvasOf(Fragment: TPhysicalBoxFragment): THTMLCanvasElement;
begin
  Result := nil;
  if Fragment.LayoutObject.Node is THTMLCanvasElement then
    Result := THTMLCanvasElement(Fragment.LayoutObject.Node);
end;

function HasNoImage(Fragment: TPhysicalBoxFragment): Boolean;
var
  Box: TLayoutImage;
begin
  Box := TLayoutImage(Fragment.LayoutObject);
  Result := (Box.Source = nil) and ((Box.Image = nil) or Box.Image.IsMissing);
  { with sizes the loader has been asked in vain, and what stands for a missing picture has no frame }
  if Result and (Box.Node is TElement) then
    Result := not TElement(Box.Node).HasAttribute(kSizesAttr);
end;

{ without border and padding }
function ContentBoxOf(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset): TPhysicalRect;
begin
  Result := TPhysicalRect.Create(Offset, Fragment.Size);
  Result.Contract(Fragment.Border + Fragment.Padding);
end;

{ what object-fit and object-position make of it }
function ReplacedContentRect(Fragment: TPhysicalBoxFragment; Images: TImageLoader; const Offset: TPhysicalOffset):
  TPhysicalRect;
var
  Style: TComputedStyle;
  Base: TPhysicalRect;
  Sizing: TNaturalSizing;
  Natural, Aspect, Size: TPhysicalSize;
  Position: TCSSValue;
  Whole: TSizeF;
  Fit: TCSSValueID;

  { a percentage is of the room that is left over }
  function PositionOf(Value: TCSSValue; const Room: TLayoutUnit): TLayoutUnit;
  begin
    Result := MinimumValueForLength(ComputedLength(Value, Style.EffectiveZoom), Room);
  end;

begin
  Style := Fragment.Style;
  Base := ContentBoxOf(Fragment, Offset);
  Result := Base;
  { a video or something without a picture fills the box }
  if not (Fragment.LayoutObject is TLayoutImage) and (CanvasOf(Fragment) = nil) or (Fragment.LayoutObject is
    TLayoutMedia) and HasNoImage(Fragment) then
    Exit;
  Fit := Style.ObjectFit;
  { the size that the picture has of its own, if any }
  if CanvasOf(Fragment) <> nil then
    with TLayoutReplaced(Fragment.LayoutObject) do
      Sizing := TNaturalSizing.Create(NaturalWidth * Style.EffectiveZoom, NaturalHeight * Style.EffectiveZoom)
  else
    Sizing := ImageOf(Fragment, Images).NaturalSizing(Style.EffectiveZoom);
  Natural := Default(TPhysicalSize);
  if Sizing.HasWidth and Sizing.HasHeight then
    Natural := TPhysicalSize.Create(LayoutUnit(Sizing.Width), LayoutUnit(Sizing.Height));
  Aspect := TPhysicalSize.Create(LayoutUnit(Sizing.RatioWidth), LayoutUnit(Sizing.RatioHeight));
  { nothing to keep in proportion }
  if Natural.IsEmpty and Aspect.IsEmpty then
    Exit;
  Size := Base.Size;
  { as large as possible within the box, or as small as possible around it }
  if ((Fit = Kw.kContain) or (Fit = Kw.kCover) or (Fit = Kw.kScaleDown)) and not Aspect.IsEmpty then
    Size := Size.FitToAspectRatio(Aspect, Fit = Kw.kCover);
  { its own size. scale-down only takes it if it is smaller }
  if (Fit = Kw.kNone) or (Fit = Kw.kScaleDown) and (Size.Width > Natural.Width) then
    { an svg can have only proportions }
    if Natural.IsEmpty then
    begin
      Whole := ImageOf(Fragment, Images).ImageSize(Style.EffectiveZoom, TSizeF.Create(Base.Width.ToFloat,
        Base.Height.ToFloat));
      Size := TPhysicalSize.Create(LayoutUnit(Whole.Width), LayoutUnit(Whole.Height));
    end
    else
      Size := Natural;
  Position := Style.ObjectPosition;
  { by default in the middle }
  Result.Size := Size;
  if Position is TCSSValuePair then
    Result.Offset := Base.Offset + TPhysicalOffset.Create(
      PositionOf(TCSSValuePair(Position).First, Base.Width - Size.Width),
      PositionOf(TCSSValuePair(Position).Second, Base.Height - Size.Height));
end;

{ of a page: in whole pixels }
function FrameRectOf(const Content: TPhysicalRect): TRect;
begin
  Result := TRect.Create(Content.Offset.Left.Round, Content.Offset.Top.Round, Content.Width.Round,
    Content.Height.Round);
end;

{ another page, already drawn, put into its frame }
procedure PaintEmbeddedPage(Context: TPaintRecorder; Page: TEmbeddedPage; const Frame: TRect);
var
  Rec: IPaintRecord;
begin
  { it may not be loaded yet }
  Rec := Page.GetRecord(Frame.Size);
  if Rec = nil then
    Exit;
  Context.Save;
  Context.Translate(Frame.X, Frame.Y);
  { it must not come out of its frame }
  Context.ClipRect(TSkRect.MakeWH(Frame.Width, Frame.Height));
  Context.DrawRecord(Rec);
  Context.Restore;
end;

{ also tells what must be drawn again when it changes }
function NeedsPaintReplaced(Fragment: TPhysicalBoxFragment; Images: TImageLoader; const Offset: TPhysicalOffset;
  out VisualRect: TRect): Boolean;
var
  Content: TPhysicalRect;
begin
  VisualRect := TRect.Create(0, 0, 0, 0);
  Content := ContentBoxOf(Fragment, Offset);
  { nothing is painted before a script has drawn }
  if CanvasOf(Fragment) <> nil then
  begin
    Result := not Content.IsEmpty and (CanvasOf(Fragment).PaintImage <> nil);
    VisualRect := ToEnclosingRect(Content);
    Exit;
  end;
  { a frame with a page in it }
  if not (Fragment.LayoutObject is TLayoutImage) then
  begin
    Result := (Fragment.LayoutObject is TLayoutReplaced) and (TLayoutReplaced(Fragment.LayoutObject).Page <> nil);
    if Result then
      VisualRect := FrameRectOf(Content);
    Exit;
  end;
  { a video without a poster draws nothing }
  if (Fragment.LayoutObject is TLayoutMedia) and (HasNoImage(Fragment)
    or TLayoutImage(Fragment.LayoutObject).Image.IsBroken) then
    Exit(False);
  if HasNoImage(Fragment) then
  begin
    { an empty frame, if it is large enough }
    Result := (Content.Width > 2) and (Content.Height > 2);
    VisualRect := ToEnclosingRect(TPhysicalRect.Create(Offset, Fragment.Size));
  end
  else
  begin
    Result := not Content.IsEmpty;
    VisualRect := ToEnclosingRect(Content);
  end;
end;

{ Part of From corresponds to what of Onto? }
function MapRect(const Part, From, Onto: TRectF): TRectF;
var
  X, Y: Single;
begin
  X := Onto.Width / From.Width;
  Y := Onto.Height / From.Height;
  Result := TRectF.Create(Onto.X + (Part.X - From.X) * X, Onto.Y + (Part.Y - From.Y) * Y, Part.Width * X,
    Part.Height * Y);
end;

procedure PaintReplaced(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; Images: TImageLoader;
  const Offset: TPhysicalOffset);
var
  Content, Whole: TPhysicalRect;
  Frame, Src: TRectF;
  Dest, Shown: TRect;
  Source: TStyleImage;
  Image: IImage;
  Size: TSizeF;
  Quality: TFilterQuality;
  Pixels: TPaintImage;
begin
  { only the box itself is seen }
  if Fragment.Style.ContentVisibility = TCSSValueID.kHidden then
    Exit;
  Content := ContentBoxOf(Fragment, Offset);
  if TLayoutReplaced(Fragment.LayoutObject).Page <> nil then
  begin
    PaintEmbeddedPage(Context, TEmbeddedPage(TLayoutReplaced(Fragment.LayoutObject).Page), FrameRectOf(Content));
    Exit;
  end;
  Pixels := nil;
  Quality := ImageQualityOf(Fragment.Style);
  if CanvasOf(Fragment) <> nil then
  begin
    Pixels := CanvasOf(Fragment).PaintImage;
    if Pixels = nil then
      Exit;
    { The original gives it a layer of its own, and those are never made smaller by halves first. }
    if Quality > kFilterLow then
      Quality := kFilterLow;
  end
  else
    Source := ImageOf(Fragment, Images);
  { the grey frame of a missing picture }
  if (Pixels = nil) and HasNoImage(Fragment) then
  begin
    Frame := TRectF.Create(ToPixelSnappedRect(Content));
    { in the middle of the pixels, so that the line is sharp }
    Frame.Inset(0.5);
    Context.StrokeRect(Frame, TColor.FromRGB(192, 192, 192), 1);
    Exit;
  end;
  if (Pixels = nil) and not Source.CanRender then
    Exit;
  Whole := ReplacedContentRect(Fragment, Images, Offset);
  { at whole pixels, so that the picture has no blurred edges }
  Dest := ToPixelSnappedRect(Whole);
  if Dest.IsEmpty then
    Exit;
  if Pixels <> nil then
    Image := TBitmapImage.Create(Pixels, Pixels, 1, False)
  else
    Image := Source.GetImage(Fragment.Style, TSizeF.Create(Whole.Width.ToFloat, Whole.Height.ToFloat));
  if Image = nil then
    Exit;
  Size := Image.Size;
  Src := TRectF.Create(0, 0, Size.Width, Size.Height);
  { only what is within the box is drawn, by cutting the picture and not by a clip }
  if not Content.Contains(Whole) then
  begin
    Shown := ToPixelSnappedRect(Content);
    Shown.Intersect(Dest);
    if Shown.IsEmpty then
      Exit;
    { the part of the picture that belongs to it }
    Src := MapRect(TRectF.Create(Shown), TRectF.Create(Dest), Src);
    Dest := Shown;
  end;
  Image.Draw(Context, TRectF.Create(Dest), Src, kSkBlendSrcOver, Quality);
end;

end.
