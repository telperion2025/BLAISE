{ blink.svg_image - a file of SVG as a picture: how large it is, and drawing it at any size. After Chromium 150's
  third_party/blink/renderer/core/svg/graphics/: svg_image.cc, svg_image_for_container.cc and
  isolated_svg_document_host.cc. Copyright (C) 2006 Eric Seidel, Copyright (C) 2008, 2009 Apple Inc., Copyright (C)
  Research In Motion Limited 2011, 2012; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt.
  What is different here:
  - It is laid out anew for each size, and kept as a list of what to draw.
  - All of it is drawn, even if only a part is seen.
  - It moves only as style sheets say, not yet with <animate> and the like. Its time goes on while it is painted, and
    is the same for all places where it is shown.
  - Not here yet: dark mode. }
unit blink.svg_image;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  SysUtils, gfx.geometry, blink.heap, blink.dom, blink.image, blink.image_resource, blink.layout_object,
  blink.style_engine, blink.svg_view_spec, blink.embedded_page, cc.paint_op_buffer;

type
  { what has happened to a picture: only to colours and places, or to its styles, which must be worked out again }
  TPictureChange = (kPictureStays, kPicturePaints, kPictureRestyles);

  TSVGImage = class(TGarbageCollected)
  private type
    TDrawing = record
      Size: TSizeF;
      { it has the pictures that are in this one }
      Engine: TStyleEngine;
      Rec: IPaintRecord;
      { of one that moves: its boxes, to be painted again }
      Page: TLaidOutPage;
    end;
  private
    FDocument: TDocument;
    FView: TSVGViewSpec;
    FSizing: TNaturalSizing;
    FDrawings: array of TDrawing;
    { that for which it is being laid out }
    FSizeNow: TSizeF;
    { what moves in it, or nil if this program has nothing that could move it. Its time begins when it is painted first }
    FMover: TGarbageCollected;
    FHasBegun: Boolean;
    FBegan, FTime, FWait: Double;
    function Root: TElement;
    function StyleFor(const Window: TSize): TStyleEngine;
    procedure FindSizing;
    procedure Prepare(View: TLayoutView);
    procedure Restyle(Engine: TStyleEngine);
    procedure MoveOn(const Size: TSizeF);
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

{ The animations of style sheets are in units that know scripts and windows, which a picture has none of. Programs with
  these units put here what a picture needs of them. }
var
  NewPictureMover: function: TGarbageCollected = nil;
  { the styles that are worked out from here on are those of the picture with this one. The result was there before }
  EnterPictureMover: function(Mover: TGarbageCollected): TGarbageCollected;
  { takes all that moves to the time Now, in seconds from its beginning. Wait is as in NotePictureWait }
  MovePicture: function(Mover: TGarbageCollected; Now: Double; Engine: TStyleEngine;
    out Wait: Double): TPictureChange;

implementation

uses
  Math, base.containers.span, base.strings.string_view, base.strings.utf_string_conversions, url.gurl, url.url_util,
  blink.atomic_string, blink.computed_style, blink.float_rounded_rect, blink.layout_geometry,
  blink.layout_unit, blink.media_values, blink.qualified_name, blink.svg_length, blink.svg_preserve_aspect_ratio,
  blink.text_encoding, blink.text_resource_decoder, blink.xml_document_parser, cc.paint_image, skia.blend_mode,
  skia.color, skia.matrix, skia.paint, skia.rect, skia.shader;

type
  { An SVG picture at one size. An SVG has to be laid out for each size that it is shown at. }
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

{ An SVG picture is a page of its own, in which no script runs. }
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
  { What follows the # chooses a part of the picture. }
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
  Visitor.Trace(FMover);
  for I := 0 to High(FDrawings) do
  begin
    Visitor.Trace(FDrawings[I].Engine);
    Visitor.Trace(FDrawings[I].Page);
  end;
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
  Result.IsPicture := True;
  if (FMover = nil) and Assigned(NewPictureMover) then
    FMover := NewPictureMover();
  Result.UpdateActiveStyle;
  Restyle(Result);
end;

procedure TSVGImage.Restyle(Engine: TStyleEngine);
var
  Around: TGarbageCollected;
begin
  Around := nil;
  if FMover <> nil then
    Around := EnterPictureMover(FMover);
  Engine.RecalcStyle;
  if FMover <> nil then
    EnterPictureMover(Around);
  FDocument.StyleChangeCount := 0;
end;

{ Lets the time go on to PictureTime. Mostly the picture is shown at one size, for which it can be changed where it is.
  Otherwise it is made anew for each size. }
procedure TSVGImage.MoveOn(const Size: TSizeF);
var
  Now: Double;
begin
  if not FHasBegun then
  begin
    FHasBegun := True;
    FBegan := PictureTime;
    FTime := -1;
  end;
  Now := PictureTime - FBegan;
  if Now = FTime then
    Exit;
  FTime := Now;
  if (Length(FDrawings) <> 1) or (FDrawings[0].Size <> Size) then
  begin
    { nothing has ever moved in it }
    if (FDrawings <> nil) and IsInfinite(FWait) then
      Exit;
    FDrawings := nil;
    SetLength(FDrawings, 1);
    FDrawings[0].Size := Size;
    FDrawings[0].Engine := StyleFor(ToRoundedSize(Size));
  end;
  case MovePicture(FMover, Now, FDrawings[0].Engine, FWait) of
    kPicturePaints:
      FDrawings[0].Rec := nil;
    kPictureRestyles:
      begin
        Restyle(FDrawings[0].Engine);
        FDrawings[0].Page := nil;
        FDrawings[0].Rec := nil;
      end;
  end;
end;

{ How large the picture itself wants to be, which can be a width, a height, both, only a ratio or nothing. }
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

{ Before the layout: the outermost <svg> takes exactly the size that was asked for. }
procedure TSVGImage.Prepare(View: TLayoutView);
var
  Box: TLayoutObject;
begin
  View.IsTransparent := True;
  Box := LayoutObjectOf(Root);
  if not (Box is TLayoutSVGRoot) then
    Exit;
  TLayoutSVGRoot(Box).ContainerSize := TPhysicalSize.Create(TLayoutUnit.FromFloatFloor(FSizeNow.Width),
    TLayoutUnit.FromFloatFloor(FSizeNow.Height));
  Box.SVG.IsInImage := True;
  Box.SVG.View := FView;
end;

{ The drawing steps for a size. They are kept, since a picture is often shown at the same size again. }
function TSVGImage.RecordFor(const Size: TSizeF): IPaintRecord;
var
  I: SizeInt;
  Drawing: TDrawing;
begin
  if Assigned(MovePicture) then
  begin
    MoveOn(Size);
    NotePictureWait(FWait);
  end;
  for I := 0 to High(FDrawings) do
    if FDrawings[I].Size = Size then
    begin
      if FDrawings[I].Rec = nil then
      begin
        if FDrawings[I].Page = nil then
        begin
          FSizeNow := Size;
          FDrawings[I].Page := TLaidOutPage.Create(FDocument, FDrawings[I].Engine, Prepare);
          FDrawings[I].Page.Lay;
        end;
        FDrawings[I].Rec := FDrawings[I].Page.Paint;
        { most pictures never move, and need no boxes after they are painted }
        if IsInfinite(FWait) then
          FDrawings[I].Page := nil;
      end;
      Exit(FDrawings[I].Rec);
    end;
  Drawing.Size := Size;
  Drawing.Page := nil;
  Drawing.Engine := StyleFor(ToRoundedSize(Size));
  FSizeNow := Size;
  Drawing.Rec := RecordPage(FDocument, Drawing.Engine, Prepare);
  SetLength(FDrawings, Length(FDrawings) + 1);
  FDrawings[High(FDrawings)] := Drawing;
  Result := Drawing.Rec;
end;

{ Size includes the zoom of the page. }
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

{ At least a ratio counts as one. }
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
  { As a pattern, for a picture with round corners and the like. }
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
  HasLayer := (Flags.Paint.Color.A < 1) or (Flags.Paint.ColorFilter <> nil) or
    (Flags.Paint.BlendMode <> kSkBlendSrcOver);
  { A picture that lets something through is drawn into a layer first, as its shapes may lie on top of each other. }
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

{ As a background that repeats. One tile with its gap is recorded and used as a pattern. }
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
