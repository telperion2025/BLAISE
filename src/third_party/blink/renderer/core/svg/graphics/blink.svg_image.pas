{ blink.svg_image - a file of SVG as a picture: how large it is, and drawing it at any size. After Chromium 150's
  third_party/blink/renderer/core/svg/graphics/: svg_image.cc, svg_image_for_container.cc and
  isolated_svg_document_host.cc. Copyright (C) 2006 Eric Seidel, Copyright (C) 2008, 2009 Apple Inc., Copyright (C)
  Research In Motion Limited 2011, 2012; Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  licences/blink-apple.txt.
  What is different here:
  - It is laid out anew for each size, and kept as a list of what to draw.
  - All of it is drawn, even if only a part is seen.
  - Not here yet: animations, dark mode. }
unit blink.svg_image;

{$mode delphi}{$H+}

interface

uses
  SysUtils, gfx.geometry, blink.heap, blink.dom, blink.image, blink.image_resource, blink.style_engine,
  blink.svg_view_spec, cc.paint_op_buffer;

type
  TSVGImage = class(TGarbageCollected)
  private type
    TDrawing = record
      Size: TSizeF;
      { it has the pictures that are in this one }
      Engine: TStyleEngine;
      Rec: IPaintRecord;
    end;
  private
    FDocument: TDocument;
    FView: TSVGViewSpec;
    FSizing: TNaturalSizing;
    FDrawings: array of TDrawing;
    function Root: TElement;
    function StyleFor(const Window: TSize): TStyleEngine;
    procedure FindSizing;
    function RecordFor(const Size: TSizeF): IPaintRecord;
  public
    { Fragment is what the address has after its # }
    constructor Create(const Data: TBytes; const Fragment: RawByteString);
    procedure Trace(Visitor: TVisitor); override;
    function IsValid: Boolean;
    property Sizing: TNaturalSizing read FSizing;
    { drawn for this size, which has the zoom of the page in it. It must not be used longer than this }
    function GetImage(const Size: TSizeF; Zoom: Single): IImage;
  end;

{ of a file }
function DocumentOfSVG(const Data: TBytes): TDocument;

implementation

uses
  base.containers.span, base.strings.string_view, base.strings.utf_string_conversions, url.gurl, url.url_util,
  blink.atomic_string, blink.block_node, blink.computed_style, blink.float_rounded_rect, blink.fragment_painter,
  blink.layout_geometry, blink.layout_object, blink.layout_result, blink.layout_tree_builder, blink.layout_unit,
  blink.media_values, blink.paint_artifact, blink.qualified_name, blink.svg_length, blink.svg_preserve_aspect_ratio,
  blink.text_encoding, blink.text_resource_decoder, blink.xml_document_parser, cc.paint_image, skia.blend_mode,
  skia.color, skia.matrix, skia.paint, skia.rect, skia.shader;

type
  TSVGContainerImage = class(TImage)
  private
    FSource: TSVGImage;
    { without the zoom }
    FContainer: TSizeF;
    FZoom: Single;
    { it is laid out in whole pixels }
    function ResidualScale: TSizeF;
  protected
    function ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean; override;
    procedure DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
      IsStrict: Boolean); override;
  public
    constructor Create(Source: TSVGImage; const Container: TSizeF; Zoom: Single);
    function HasIntrinsicSize: Boolean; override;
    function Size: TSizeF; override;
    function WholeSize: TSize; override;
    procedure DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling; Blend: TSkBlendMode;
      Quality: TFilterQuality); override;
  end;

function IsSVGRoot(Element: TElement): Boolean;
begin
  Result := (Element <> nil) and Element.IsSVGElement and (Element.TagQName.Impl.SVGTag = kSVGSvgTag);
end;

function DocumentOfSVG(const Data: TBytes): TDocument;
var
  Text: RawByteString;
begin
  SetLength(Text, Length(Data));
  if Text <> '' then
    Move(Data[0], Text[1], Length(Text));
  Result := ParseXMLDocument(TTextResourceDecoder.Create(TResourceContentType.kXML, UTF8Encoding).Decode(
    AsByteSpan(Text)));
end;

{ TSVGImage }

constructor TSVGImage.Create(const Data: TBytes; const Fragment: RawByteString);
var
  Name: UnicodeString;
begin
  inherited Create;
  FDocument := DocumentOfSVG(Data);
  if not IsValid then
    Exit;
  if Fragment <> '' then
  begin
    Name := UTF8ToUTF16(SV(DecodeUrlEscapeSequences(SV(Fragment), TDecodeUrlMode.kUtf8)));
    FDocument.CSSTarget := FDocument.GetElementById(TAtomicString.Create(Name));
    FView := ParseSVGViewSpec(Name, FDocument.CSSTarget);
  end;
  FindSizing;
end;

procedure TSVGImage.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  Visitor.Trace(FDocument);
  Visitor.Trace(FView);
  for I := 0 to High(FDrawings) do
    Visitor.Trace(FDrawings[I].Engine);
  inherited;
end;

function TSVGImage.Root: TElement;
begin
  Result := FDocument.DocumentElement;
end;

function TSVGImage.IsValid: Boolean;
begin
  Result := IsSVGRoot(FDocument.DocumentElement);
end;

function TSVGImage.StyleFor(const Window: TSize): TStyleEngine;
begin
  { only what is in the file itself is loaded }
  Result := TStyleEngine.Create(FDocument, TGURL.Create(SV('about:blank')),
    TMediaValuesData.Create(Window.Width, Window.Height));
  Result.UpdateActiveStyle;
  Result.RecalcStyle;
end;

procedure TSVGImage.FindSizing;
var
  Style: TComputedStyle;
begin
  StyleFor(TSize.Create(0, 0));
  Style := TComputedStyle(Root.Style);
  FSizing := NaturalSizingOfSVG(Root, Style, Style, TSizeF.Create(0, 0));
  if (FView <> nil) and FView.HasViewBox and not ((FSizing.Width > 0) and (FSizing.Height > 0)) then
  begin
    FSizing.RatioWidth := 0;
    FSizing.RatioHeight := 0;
    if not FView.ViewBox.IsEmpty then
    begin
      FSizing.RatioWidth := FView.ViewBox.Width;
      FSizing.RatioHeight := FView.ViewBox.Height;
    end;
  end;
  if not (FSizing.HasWidth and FSizing.HasHeight) and TSVGPreserveAspectRatio.Parse(UnicodeString(
    Root.GetAttribute(TQualifiedName(kSVGPreserveAspectRatioAttr)))).IsNone then
    FSizing := Default(TNaturalSizing);
end;

function TSVGImage.RecordFor(const Size: TSizeF): IPaintRecord;
var
  I: SizeInt;
  Drawing: TDrawing;
  Builder: TLayoutTreeBuilder;
  View: TLayoutView;
  Fragment: TPhysicalBoxFragment;
  Artifact: TPaintArtifact;
  List: TDisplayItemList;

  procedure Lay;
  var
    Box: TLayoutObject;
  begin
    Builder.Free;
    Builder := TLayoutTreeBuilder.Create(Drawing.Engine);
    View := Builder.Build(FDocument);
    View.IsTransparent := True;
    Box := LayoutObjectOf(Root);
    if Box is TLayoutSVGRoot then
    begin
      TLayoutSVGRoot(Box).ContainerSize := TPhysicalSize.Create(TLayoutUnit.FromFloatFloor(Size.Width),
        TLayoutUnit.FromFloatFloor(Size.Height));
      Box.SVG.IsInImage := True;
      Box.SVG.View := FView;
    end;
    Fragment := LayoutPage(View).Box;
  end;

begin
  for I := 0 to High(FDrawings) do
    if FDrawings[I].Size = Size then
      Exit(FDrawings[I].Rec);
  Drawing.Size := Size;
  Drawing.Engine := StyleFor(ToRoundedSize(Size));
  Builder := nil;
  Artifact := nil;
  List := nil;
  try
    Lay;
    { fonts that are in the file are read once it is known that they are needed }
    if Drawing.Engine.FontSelector.Loader.HasWaiting then
    begin
      Drawing.Engine.FontSelector.Loader.LoadWaiting;
      Drawing.Engine.RecalcStyle;
      Lay;
    end;
    Artifact := TPaintArtifact.Create;
    PaintPage(View, Fragment, Drawing.Engine.Images, Artifact);
    List := Artifact.ToDisplayList(Artifact.Trees.Root);
    Drawing.Rec := List.AsRecord;
  finally
    List.Free;
    Artifact.Free;
    Builder.Free;
  end;
  SetLength(FDrawings, Length(FDrawings) + 1);
  FDrawings[High(FDrawings)] := Drawing;
  Result := Drawing.Rec;
end;

function TSVGImage.GetImage(const Size: TSizeF; Zoom: Single): IImage;
begin
  Result := TSVGContainerImage.Create(Self, TSizeF.Create(Size.Width / Zoom, Size.Height / Zoom), Zoom);
end;

{ TSVGContainerImage }

constructor TSVGContainerImage.Create(Source: TSVGImage; const Container: TSizeF; Zoom: Single);
begin
  inherited Create;
  FSource := Source;
  FContainer := Container;
  FZoom := Zoom;
end;

function TSVGContainerImage.HasIntrinsicSize: Boolean;
begin
  Result := FSource.Sizing.HasWidth or FSource.Sizing.HasHeight or (FSource.Sizing.RatioWidth > 0);
end;

function TSVGContainerImage.Size: TSizeF;
begin
  Result := TSizeF.Create(FContainer.Width * FZoom, FContainer.Height * FZoom);
end;

function TSVGContainerImage.WholeSize: TSize;
begin
  Result := ToRoundedSize(Size);
end;

function TSVGContainerImage.ResidualScale: TSizeF;
var
  Whole: TSize;
begin
  Whole := ToRoundedSize(FContainer);
  Result := TSizeF.Create(Whole.Width / FContainer.Width, Whole.Height / FContainer.Height);
end;

function TSVGContainerImage.ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean;
var
  Scale: TSizeF;
  M: TSkMatrix;
begin
  Result := not FContainer.IsEmpty;
  if not Result then
    Exit;
  Scale := ResidualScale;
  M := Local;
  M.PreScale(Scale.Width * FZoom, Scale.Height * FZoom);
  Flags.Shader := MakeRecordPaintShader(FSource.RecordFor(FContainer),
    TSkRect.MakeWH(FContainer.Width, FContainer.Height), kSkTileClamp, kSkTileClamp, M);
end;

procedure TSVGContainerImage.DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
  IsStrict: Boolean);
var
  Part: TRectF;
  Scale: TSizeF;
  Bounds: TSkRect;
  M: TSkMatrix;
  HasLayer: Boolean;
begin
  if FContainer.IsEmpty then
    Exit;
  Scale := ResidualScale;
  Part := TRectF.Create(Src.X / FZoom, Src.Y / FZoom, Single(Src.Width / FZoom) * Scale.Width,
    Single(Src.Height / FZoom) * Scale.Height);
  HasLayer := (Flags.Paint.Color.A < 1) or (Flags.Paint.ColorFilter <> kSkNoColorFilter) or
    (Flags.Paint.BlendMode <> kSkBlendSrcOver);
  if HasLayer then
  begin
    Bounds := ToSkRect(Dest);
    Context.SaveLayer(@Bounds, Flags);
  end;
  Context.Save;
  Context.ClipRect(ToSkRect(TRectF.Create(gfx.geometry.ToEnclosingRect(Dest))));
  if not TSkMatrix.RectToRect(ToSkRect(Part), ToSkRect(Dest), kSkFillScaleToFit, M) then
    M := TSkMatrix.Scale(0, 0);
  Context.Concat(M);
  Context.DrawRecord(FSource.RecordFor(FContainer));
  Context.Restore;
  if HasLayer then
    Context.Restore;
end;

procedure TSVGContainerImage.DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling;
  Blend: TSkBlendMode; Quality: TFilterQuality);
var
  Tile, Spaced: TRectF;
  Flags: TPaintFlags;
  Recorder: TPaintRecorder;
begin
  if FContainer.IsEmpty then
    Exit;
  Tile := Tiling.ImageRect;
  Tile.Scale(Tiling.Scale.X, Tiling.Scale.Y);
  Spaced := Tile;
  Spaced.Width := Spaced.Width + Tiling.Spacing.Width;
  Spaced.Height := Spaced.Height + Tiling.Spacing.Height;
  Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
  Flags.Paint.BlendMode := Blend;
  Flags.Quality := Quality;
  Recorder := TPaintRecorder.Create;
  try
    if not Tiling.Spacing.IsZero then
      Recorder.ClipRect(ToSkRect(Tile));
    DrawWithFlags(Recorder, TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), False), Tile, Tiling.ImageRect, True);
    Flags.Shader := MakeRecordPaintShader(Recorder.Finish, ToSkRect(Spaced), kSkTileRepeat, kSkTileRepeat,
      TSkMatrix.Translate(Tiling.Phase.X + Spaced.X, Tiling.Phase.Y + Spaced.Y));
  finally
    Recorder.Free;
  end;
  Context.DrawRect(ToSkRect(Dest), Flags);
end;

end.
