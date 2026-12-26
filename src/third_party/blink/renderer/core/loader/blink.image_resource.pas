{ blink.image_resource - the pictures of a page. After Chromium 150's
  third_party/blink/renderer/core/loader/resource/image_resource_content.*, core/svg/graphics/svg_image.* and
  core/style/style_image.*. Copyright 1999 Lars Knoll, 2004-2010 Apple Inc., 2006 Eric Seidel. Pascal version
  copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - A picture is there as soon as it is asked for. }
unit blink.image_resource;
{$mode delphi}{$H+}

interface

uses
  SysUtils, url.gurl, blink.heap, blink.hash_map, blink.atomic_string, blink.dom, blink.css_value, blink.image_decoder;

type
  TLoadImage = function(const Url: TGURL; out Data: TBytes): Boolean of object;

  { what a picture says about its size, in pixels of CSS. One that can be drawn in any size may have only a ratio }
  TNaturalSizing = record
    HasWidth, HasHeight: Boolean;
    Width, Height: Single;
    RatioWidth, RatioHeight: Single;
    class function Create(const AWidth, AHeight: Single): TNaturalSizing; static;
  end;

  TImageResource = class(TGarbageCollected)
  private
    FData: TBytes;
    FInfo: TImageInfo;
    FSizing: TNaturalSizing;
    FIsBroken: Boolean;
    procedure ReadSvg;
  public
    constructor Create(const Data: TBytes);
    { it was not found, or cannot be shown }
    property IsBroken: Boolean read FIsBroken;
    { nothing was found }
    function IsMissing: Boolean; inline;
    property Data: TBytes read FData;
    property Info: TImageInfo read FInfo;
    property Sizing: TNaturalSizing read FSizing;
  end;

  TImageLoader = class(TGarbageCollected)
  private
    { by address }
    FKnown: THashMap<RawByteString, TImageResource>;
    FOnLoadImage: TLoadImage;
  public
    procedure Trace(Visitor: TVisitor); override;
    function Load(const Url: TGURL): TImageResource;
    { one of CSS. nil if it is made, such as a gradient. Scale is how many of its pixels are one of CSS }
    function ImageOf(Value: TCSSValue; out Scale: Double): TImageResource;
    property OnLoadImage: TLoadImage read FOnLoadImage write FOnLoadImage;
  end;

implementation

uses
  gfx.geometry, base.strings.string_view, base.strings.utf_string_conversions, blink.network_utils, blink.string_view,
  blink.qualified_name, blink.html_document_parser, blink.css_image_values, blink.css_primitive_value,
  blink.svg_length;

{ TNaturalSizing }

class function TNaturalSizing.Create(const AWidth, AHeight: Single): TNaturalSizing;
begin
  Result.HasWidth := True;
  Result.HasHeight := True;
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.RatioWidth := AWidth;
  Result.RatioHeight := AHeight;
end;

{ TImageResource }

constructor TImageResource.Create(const Data: TBytes);
begin
  inherited Create;
  FData := Data;
  if ReadImageInfo(Data, FInfo) then
    FSizing := TNaturalSizing.Create(FInfo.Width, FInfo.Height)
  else
  begin
    FIsBroken := True;
    if FInfo.Kind = TImageKind.kUnknown then
      ReadSvg;
  end;
end;

procedure TImageResource.ReadSvg;
var
  Text: RawByteString;
  Node: TNode;
begin
  SetLength(Text, Length(FData));
  if Text <> '' then
    Move(FData[0], Text[1], Length(Text));
  if Pos('<svg', Text) = 0 then
    Exit;
  Node := ParseHTMLDocument(UTF8ToUTF16(SV(Text)));
  while (Node <> nil) and not (Node.IsElementNode and (TElement(Node).TagQName.Impl.SVGTag = kSVGSvgTag)) do
    Node := NextElement(Node);
  if Node = nil then
    Exit;
  FIsBroken := False;
  FSizing := NaturalSizingOfSVG(TElement(Node), nil, nil, TSizeF.Create(0, 0));
end;

function TImageResource.IsMissing: Boolean;
begin
  Result := FData = nil;
end;

{ TImageLoader }

procedure TImageLoader.Trace(Visitor: TVisitor);
var
  Entry: THashMap<RawByteString, TImageResource>.PEntry;
begin
  for Entry in FKnown do
    Visitor.Trace(Entry.Value);
  inherited;
end;

function TImageLoader.Load(const Url: TGURL): TImageResource;
var
  Key: RawByteString;
  Data: TBytes;
  IsThere: Boolean;
begin
  Key := Url.PossiblyInvalidSpec;
  if FKnown.Contains(Key) then
    Exit(FKnown.At(Key));
  Data := nil;
  if Url.SchemeIs('data') then
    IsThere := ReadDataUrl(Url, Data)
  else
    IsThere := Url.IsValid and Assigned(FOnLoadImage) and FOnLoadImage(Url, Data);
  if not IsThere then
    Data := nil;
  Result := TImageResource.Create(Data);
  FKnown.Insert(Key, Result);
end;

function TImageLoader.ImageOf(Value: TCSSValue; out Scale: Double): TImageResource;
var
  Option: TCSSImageSetOptionValue;
begin
  Scale := 1;
  Result := nil;
  if Value is TCSSImageSetValue then
  begin
    Option := TCSSImageSetValue(Value).GetBestOption(1, nil);
    if Option = nil then
      Exit;
    Scale := Option.Resolution.ComputeDotsPerPixel(nil);
    Value := Option.Image;
  end;
  if Value is TCSSImageValue then
    Result := Load(TGURL.Create(SV(TCSSImageValue(Value).UrlData.ResolvedUrl.Text)));
end;

end.
