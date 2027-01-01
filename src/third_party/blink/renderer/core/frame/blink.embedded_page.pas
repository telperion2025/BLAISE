{ blink.embedded_page - a page within another one: that of an iframe, or of an object or embed. After Chromium 150's
  third_party/blink/renderer/core/: html/html_frame_element_base.*, html/html_iframe_element.*, html/image_document.cc,
  html/text_document.cc and paint/embedded_content_painter.cc. Copyright (C) 1999, 2000 Lars Knoll, Antti Koivisto,
    Simon
  Hausmann, Dirk Mueller, 2004, 2006, 2008, 2009 Apple Inc. All rights reserved. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - Without a window around it, it is read and laid out once it has to be drawn. The page of a frame that lives, with
    scripts of its own, is drawn as it is at that moment.
  - It has the size in pixels that it has in the page around it, whatever the zoom of that is. }
unit blink.embedded_page;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  SysUtils, gfx.geometry, blink.heap, url.gurl, blink.dom, blink.layout_object, blink.layout_result,
  blink.layout_tree_builder, blink.style_engine, cc.paint_op_buffer;

type
  { may be nil. It sees each view before it is laid out }
  TPrepareView = procedure(View: TLayoutView) of object;

  TEmbeddedPage = class(TGarbageCollected)
  private
    FOwner: TElement;
    { that of the page around it, and its own }
    FOuter, FEngine: TStyleEngine;
    FDocument: TDocument;
    FSize: TSize;
    FRecord: IPaintRecord;
    function Load: Boolean;
    function IsWithinItself(const Url: TGURL): Boolean;
    procedure SetMargins;
    procedure Prepare(View: TLayoutView);
  public
    constructor Create(Owner: TElement; Outer: TStyleEngine);
    procedure Trace(Visitor: TVisitor); override;
    { drawn in this size. nil if there is nothing in it }
    function GetRecord(const Size: TSize): IPaintRecord;
    { it has another origin than the page around it, so it is drawn by itself }
    function IsFromElsewhere: Boolean;
  end;

  { What Engine has styles for, in boxes. It can be painted again and again, as long as nothing else lays out the same
    document. }
  TLaidOutPage = class(TGarbageCollected)
  private
    FDocument: TDocument;
    FEngine: TStyleEngine;
    FPrepare: TPrepareView;
    FBuilder: TLayoutTreeBuilder;
    FView: TLayoutView;
    FFragment: TPhysicalBoxFragment;
  public
    constructor Create(Document: TDocument; Engine: TStyleEngine; Prepare: TPrepareView);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    procedure Lay;
    function Paint: IPaintRecord;
  end;

{ lays out what Engine has styles for, and draws it }
function RecordPage(Document: TDocument; Engine: TStyleEngine; Prepare: TPrepareView): IPaintRecord;

var
  { False if no frame belongs to that element. If there is one, Rec is what it shows now, or nil if that is nothing }
  RecordFrame: function(Owner: TElement; out Rec: IPaintRecord): Boolean;

implementation

uses
  base.containers.span, base.strings.string_view, blink.atomic_string, blink.block_node,
  blink.embedded_content, blink.fragment_painter, blink.html_document_parser, blink.html_parser_idioms,
  blink.media_controls, blink.media_values, blink.network_utils,
  blink.paint_artifact, blink.qualified_name, blink.text_encoding, blink.text_resource_decoder,
  blink.xml_document_parser;

const
  { so many pages may be within each other }
  kDeepest = 16;

var
  { the addresses of the pages around the one that is being drawn }
  Around: array of RawByteString;

constructor TLaidOutPage.Create(Document: TDocument; Engine: TStyleEngine; Prepare: TPrepareView);
begin
  inherited Create;
  FDocument := Document;
  FEngine := Engine;
  FPrepare := Prepare;
end;

destructor TLaidOutPage.Destroy;
begin
  FBuilder.Free;
  inherited;
end;

procedure TLaidOutPage.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FDocument);
  Visitor.Trace(FEngine);
  Visitor.Trace(FView);
  Visitor.Trace(FFragment);
end;

procedure TLaidOutPage.Lay;

  procedure Once;
  begin
    FreeAndNil(FBuilder);
    FBuilder := TLayoutTreeBuilder.Create(FEngine);
    FView := FBuilder.Build(FDocument);
    if Assigned(FPrepare) then
      FPrepare(FView);
    FFragment := LayoutPage(FView).Box;
  end;

begin
  Once;
  { which fonts it takes is known only once there are letters to be drawn }
  while FEngine.FontSelector.Loader.HasWaiting do
  begin
    FEngine.FontSelector.Loader.LoadWaiting;
    FEngine.RecalcStyle;
    Once;
  end;
  { The controls of a video depend on how large it came out, and the size of the page can depend on the controls. }
  while UpdateMediaControls(FDocument) do
  begin
    FEngine.RecalcStyle;
    Once;
  end;
end;

function TLaidOutPage.Paint: IPaintRecord;
var
  Artifact: TPaintArtifact;
  List: TDisplayItemList;
begin
  List := nil;
  Artifact := TPaintArtifact.Create;
  try
    PaintPage(FView, FFragment, FEngine.Images, Artifact);
    List := Artifact.ToDisplayList(Artifact.Trees.Root);
    Result := List.AsRecord;
  finally
    List.Free;
    Artifact.Free;
  end;
end;

{ Lays out and paints the inner page, all in one go. What comes out is a record of drawing steps that the outer page can
  play in the place of its frame. }
function RecordPage(Document: TDocument; Engine: TStyleEngine; Prepare: TPrepareView): IPaintRecord;
var
  Page: TLaidOutPage;
begin
  Page := TLaidOutPage.Create(Document, Engine, Prepare);
  Page.Lay;
  Result := Page.Paint;
end;

{ A page that shows nothing but a picture. }
function DocumentOfImage(const Url: TGURL): TDocument;
var
  Image: TElement;
begin
  Result := ParseHTMLDocument('<!DOCTYPE html><html><body style="margin: 0px"><img style="display: block">');
  Result.CompatibilityMode := kNoQuirksMode;
  Image := NextElement(Result);
  while Image.HTMLTag <> kImgTag do
    Image := NextElement(Image);
  Image.SetAttribute(TQualifiedName(kSrcAttr), TAtomicString.Create(UnicodeString(Url.Spec)));
end;

{ A page that shows plain text as it is, the way that Chromium wraps it in a <pre>. }
function DocumentOfText(const Text: UnicodeString): TDocument;
var
  Pre: TElement;
begin
  Result := ParseHTMLDocument('<html><head></head><body><pre style="word-wrap: break-word; white-space: pre-wrap;">');
  Result.CompatibilityMode := kNoQuirksMode;
  Pre := NextElement(Result);
  while Pre.HTMLTag <> kPreTag do
    Pre := NextElement(Pre);
  Pre.AppendChild(TText.Create(Result, Text));
end;

{ TEmbeddedPage }

constructor TEmbeddedPage.Create(Owner: TElement; Outer: TStyleEngine);
begin
  inherited Create;
  FOwner := Owner;
  FOuter := Outer;
end;

procedure TEmbeddedPage.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FOwner);
  Visitor.Trace(FOuter);
  Visitor.Trace(FEngine);
  Visitor.Trace(FDocument);
  inherited;
end;

{ once it may be }
function TEmbeddedPage.IsWithinItself(const Url: TGURL): Boolean;
var
  I, Count: SizeInt;
begin
  Count := 0;
  for I := 0 to High(Around) do
    if Url.GetWithoutRef.Spec = Around[I] then
      Inc(Count);
  Result := (Count > 1) or (Length(Around) > kDeepest);
end;

{ marginwidth and marginheight are for the body of the page }
procedure TEmbeddedPage.SetMargins;
const
  kNames: array[0..1] of THTMLAttr = (kMarginwidthAttr, kMarginheightAttr);
var
  Body: TElement;
  Name: THTMLAttr;
  Value: LongInt;
begin
  Body := FDocument.DocumentElement;
  if Body = nil then
    Exit;
  Body := Body.FirstElementChild;
  while (Body <> nil) and (Body.HTMLTag <> kBodyTag) do
    Body := NextElementSibling(Body);
  if Body = nil then
    Exit;
  for Name in kNames do
    if FOwner.HasAttribute(TQualifiedName(Name)) and not Body.HasAttribute(TQualifiedName(Name))
      and ParseHTMLInteger(UnicodeString(FOwner.GetAttribute(TQualifiedName(Name))), Value) and (Value >= 0) then
      Body.SetAttribute(TQualifiedName(Name), TAtomicString.Create(UnicodeString(IntToStr(Value))));
end;

{ Fetches the page and parses it according to its type. False if there is nothing that could be shown. }
function TEmbeddedPage.Load: Boolean;
var
  Url: TGURL;
  Data: TBytes;
  Bytes: RawByteString;
  Mime: UnicodeString;
  IsThere: Boolean;

  function Decoded(Kind: TResourceContentType; const Encoding: TTextEncoding): UnicodeString;
  begin
    Result := TTextResourceDecoder.Create(Kind, Encoding).Decode(AsByteSpan(Bytes));
  end;

begin
  Result := False;
  { srcdoc holds the page itself and goes before src. }
  if FOwner.HasTagName(kIframeTag) and FOwner.HasAttribute(TQualifiedName(kSrcdocAttr)) then
  begin
    FDocument := ParseHTMLDocument(UnicodeString(FOwner.GetAttribute(TQualifiedName(kSrcdocAttr))));
    FDocument.CompatibilityMode := kNoQuirksMode;
    Url := FOuter.BaseUrl;
  end
  else
  begin
    if EmbeddedUrl(FOwner) = '' then
      Exit;
    Url := FOuter.CompleteUrl(EmbeddedUrl(FOwner));
    if not Url.IsValid or IsWithinItself(Url) then
      Exit;
    Data := nil;
    if Url.SchemeIs('data') then
      IsThere := ReadDataUrl(Url, Data)
    else
      IsThere := Assigned(FOuter.Images.OnLoadImage) and FOuter.Images.OnLoadImage(Url, Data);
    if not IsThere then
      Exit;
    SetLength(Bytes, Length(Data));
    if Bytes <> '' then
      Move(Data[0], Bytes[1], Length(Bytes));
    Mime := MimeTypeOfUrl(UnicodeString(Url.Spec));
    if (Mime = 'image/svg+xml') or (Mime = 'application/xhtml+xml') or (Mime = 'text/xml')
      or (Mime = 'application/xml') then
      FDocument := ParseXMLDocument(Decoded(TResourceContentType.kXML, UTF8Encoding))
    else if Copy(Mime, 1, 6) = 'image/' then
      FDocument := DocumentOfImage(Url)
    else if (Mime = 'text/html') or (Mime = '') then
      FDocument := ParseHTMLDocument(Decoded(TResourceContentType.kHTML, Latin1Encoding))
    else if Copy(Mime, 1, 5) = 'text/' then
      FDocument := DocumentOfText(Decoded(TResourceContentType.kPlainText, Latin1Encoding))
    else
      Exit;
    { What the :target selector will find. }
    if Url.HasRef then
      FDocument.CSSTarget := FDocument.GetElementById(TAtomicString.Create(UnicodeString(Url.Ref)));
  end;
  SetMargins;
  FEngine := TStyleEngine.Create(FDocument, Url, TMediaValuesData.Create(FSize.Width, FSize.Height));
  FEngine.OnLoadStyleSheet := FOuter.OnLoadStyleSheet;
  { The inner page gets everything from where the outer one gets it. }
  FEngine.MayHaveFocus := False;
  FEngine.Images.OnLoadImage := FOuter.Images.OnLoadImage;
  FEngine.Images.PixelRatio := FOuter.Images.PixelRatio;
  FEngine.FontSelector.Loader.OnLoadFont := FOuter.FontSelector.Loader.OnLoadFont;
  FEngine.UpdateActiveStyle;
  FEngine.RecalcStyle;
  Result := True;
end;

{ Without a background of its own the outer page shows through. }
procedure TEmbeddedPage.Prepare(View: TLayoutView);
begin
  View.IsTransparent := True;
end;

{ Does it come from another origin, that is another host, scheme or port? Then nobody outside may find out what it
  shows. }
function TEmbeddedPage.IsFromElsewhere: Boolean;
var
  Url, Base: TGURL;
begin
  if FOwner.HasTagName(kIframeTag) and FOwner.HasAttribute(TQualifiedName(kSrcdocAttr)) or
    (EmbeddedUrl(FOwner) = '') then
    Exit(False);
  Url := FOuter.CompleteUrl(EmbeddedUrl(FOwner));
  Base := FOuter.BaseUrl;
  Result := Url.IsValid and not Url.SchemeIs('about') and ((Url.Host <> Base.Host) or (Url.Scheme <> Base.Scheme)
    or (Url.Port <> Base.Port));
end;

{ The drawing steps for a frame of this size. They are kept until another size is asked for. }
function TEmbeddedPage.GetRecord(const Size: TSize): IPaintRecord;
begin
  { With scripts running, the frame has a living page of its own, which is drawn instead. }
  if Assigned(RecordFrame) and RecordFrame(FOwner, Result) then
    Exit;
  if (FRecord <> nil) and (FSize = Size) then
    Exit(FRecord);
  Result := nil;
  if Size.IsEmpty then
    Exit;
  FSize := Size;
  Insert(FOuter.BaseUrl.GetWithoutRef.Spec, Around, Length(Around));
  try
    if Load then
      Result := RecordPage(FDocument, FEngine, Prepare);
  finally
    Delete(Around, High(Around), 1);
  end;
  FRecord := Result;
end;

end.
