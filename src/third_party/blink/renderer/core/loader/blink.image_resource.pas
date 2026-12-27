{ blink.image_resource - the pictures of a page. After Chromium 150's
  third_party/blink/renderer/core/loader/resource/image_resource_content.*, core/svg/graphics/svg_image.* and
  core/style/style_image.*. Copyright 1999 Lars Knoll, 2004-2010 Apple Inc., 2006 Eric Seidel. Pascal version
  copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - A picture is there as soon as it is asked for. }
unit blink.image_resource;
{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  SysUtils, gfx.geometry, url.gurl, blink.heap, blink.hash_map, blink.atomic_string, blink.dom, blink.css_value,
  blink.image, blink.image_decoder, cc.paint_image;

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
    { what comes of Data, once it is needed: as it is there, and turned }
    FRaw, FUpright: TPaintImage;
    { nil if it is none }
    FSvg: TGarbageCollected;
    procedure ReadSvg(const Fragment: RawByteString);
  public
    { Fragment is what the address has after its # }
    constructor Create(const Data: TBytes; const Fragment: RawByteString = '');
    { nothing that is seen, as long as a picture has not come }
    constructor CreateEmpty;
    procedure Trace(Visitor: TVisitor); override;
    destructor Destroy; override;
    { it was not found, or cannot be shown }
    property IsBroken: Boolean read FIsBroken;
    { nothing was found }
    function IsMissing: Boolean; inline;
    { made of shapes, not of pixels }
    function IsDrawing: Boolean; inline;
    { for this size, which has the zoom of the page in it, if it can have any. nil if it cannot be drawn. It must not be
      used longer than this }
    function GetImage(const Size: TSizeF; Zoom: Single): IImage;
    property Data: TBytes read FData;
    property Info: TImageInfo read FInfo;
    property Sizing: TNaturalSizing read FSizing;
  end;

  TComesLater = function(const Url: TGURL): Boolean of object;

  TImageLoader = class(TGarbageCollected)
  private
    { by address }
    FKnown: THashMap<RawByteString, TImageResource>;
    FOnLoadImage: TLoadImage;
    FOnComesLater: TComesLater;
    { stands in for all that are on their way }
    FNotYet: TImageResource;
    FBrokenImage: TImageResource;
  public
    procedure Trace(Visitor: TVisitor); override;
    function Load(const Url: TGURL): TImageResource;
    { nil if it was not asked for }
    function Find(const Url: TGURL): TImageResource;
    { what is shown instead of one that is broken }
    function BrokenImage: TImageResource;
    { one of CSS. nil if it is made, such as a gradient. Scale is how many of its pixels are one of CSS }
    function ImageOf(Value: TCSSValue; out Scale: Double): TImageResource;
    { True if it is on its way and must not be waited for. Then something without a size is shown until it is there }
    property OnComesLater: TComesLater read FOnComesLater write FOnComesLater;
    property OnLoadImage: TLoadImage read FOnLoadImage write FOnLoadImage;
  end;

implementation

uses
  base.strings.string_view, blink.network_utils, blink.css_image_values, blink.css_primitive_value,
  blink.svg_image, skia.image, skia.pixmap;

type
  { pixels are read once they are needed }
  TEncodedPaintImage = class(TPaintImage)
  private
    FData: TBytes;
    FInfo: TImageInfo;
  protected
    function Decode(Width, Height: LongInt): ISkImage; override;
  public
    constructor Create(const Data: TBytes; const Info: TImageInfo);
  end;

  { another one, turned as Orientation says }
  TTurnedPaintImage = class(TPaintImage)
  private
    FSource: TPaintImage;
    FOrientation: LongInt;
  protected
    function Decode(Width, Height: LongInt): ISkImage; override;
  public
    constructor Create(Source: TPaintImage; Orientation: LongInt);
  end;

{ TEncodedPaintImage }

constructor TEncodedPaintImage.Create(const Data: TBytes; const Info: TImageInfo);
begin
  if Info.Orientation >= 5 then
    inherited Create(Info.Height, Info.Width)
  else
    inherited Create(Info.Width, Info.Height);
  FData := Data;
  FInfo := Info;
end;

function TEncodedPaintImage.Decode(Width, Height: LongInt): ISkImage;
var
  Bitmap: TSkBitmap;
begin
  Result := nil;
  if DecodeImage(FData, FInfo, Width, Height, Bitmap) then
    Result := SkMakeImage(Bitmap);
end;

{ TTurnedPaintImage }

constructor TTurnedPaintImage.Create(Source: TPaintImage; Orientation: LongInt);
begin
  if Orientation >= 5 then
    inherited Create(Source.Height, Source.Width)
  else
    inherited Create(Source.Width, Source.Height);
  FSource := Source;
  FOrientation := Orientation;
end;

function TTurnedPaintImage.Decode(Width, Height: LongInt): ISkImage;
var
  Src: TSkPixmap;
  Turned: TSkBitmap;
  X, Y, FromX, FromY: LongInt;
begin
  Result := nil;
  if (Width <> Self.Width) or (Height <> Self.Height) or (FSource.Image = nil) then
    Exit;
  Src := FSource.Image.Pixmap;
  Turned.Allocate(Width, Height);
  for Y := 0 to Height - 1 do
    for X := 0 to Width - 1 do
    begin
      { from 5 on rows have become columns }
      FromX := X;
      FromY := Y;
      if FOrientation >= 5 then
      begin
        FromX := Y;
        FromY := X;
      end;
      if FOrientation in [2, 3, 7, 8] then
        FromX := Src.Width - 1 - FromX;
      if FOrientation in [3, 4, 6, 7] then
        FromY := Src.Height - 1 - FromY;
      Turned.Pixmap.Addr32(X, Y)^ := Src.Addr32(FromX, FromY)^;
    end;
  Result := SkMakeImage(Turned);
end;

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

constructor TImageResource.Create(const Data: TBytes; const Fragment: RawByteString);
begin
  inherited Create;
  FData := Data;
  if ReadImageInfo(Data, FInfo) then
    FSizing := TNaturalSizing.Create(FInfo.Width, FInfo.Height)
  else
  begin
    FIsBroken := True;
    if FInfo.Kind = TImageKind.kUnknown then
      ReadSvg(Fragment);
  end;
end;

constructor TImageResource.CreateEmpty;
begin
  FSizing := TNaturalSizing.Create(0, 0);
end;

procedure TImageResource.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FSvg);
  inherited;
end;

destructor TImageResource.Destroy;
begin
  if FUpright <> FRaw then
    FUpright.Free;
  FRaw.Free;
  inherited;
end;

function TImageResource.GetImage(const Size: TSizeF; Zoom: Single): IImage;
begin
  if FSvg <> nil then
    Exit(TSVGImage(FSvg).GetImage(Size, Zoom));
  if FIsBroken or (FInfo.Kind = TImageKind.kUnknown) then
    Exit(nil);
  if FRaw = nil then
  begin
    FRaw := TEncodedPaintImage.Create(FData, FInfo);
    FUpright := FRaw;
    if FInfo.Orientation > 1 then
      FUpright := TTurnedPaintImage.Create(FRaw, FInfo.Orientation);
  end;
  Result := TBitmapImage.Create(FRaw, FUpright, FInfo.Orientation, False);
end;

procedure TImageResource.ReadSvg(const Fragment: RawByteString);
var
  Svg: TSVGImage;
begin
  if FData = nil then
    Exit;
  Svg := TSVGImage.Create(FData, Fragment);
  if not Svg.IsValid then
    Exit;
  FSvg := Svg;
  FIsBroken := False;
  FSizing := Svg.Sizing;
end;

function TImageResource.IsDrawing: Boolean;
begin
  Result := FSvg <> nil;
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
  Visitor.Trace(FBrokenImage);
  Visitor.Trace(FNotYet);
  inherited;
end;

function TImageLoader.Find(const Url: TGURL): TImageResource;
var
  Key: RawByteString;
begin
  Result := nil;
  Key := Url.PossiblyInvalidSpec;
  if FKnown.Contains(Key) then
    Result := FKnown.At(Key);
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
  if Url.IsValid and Assigned(FOnComesLater) and FOnComesLater(Url) then
  begin
    if FNotYet = nil then
      FNotYet := TImageResource.CreateEmpty;
    Exit(FNotYet);
  end;
  if Url.SchemeIs('data') then
    IsThere := ReadDataUrl(Url, Data)
  else
    IsThere := Url.IsValid and Assigned(FOnLoadImage) and FOnLoadImage(Url, Data);
  if not IsThere then
    Data := nil;
  Result := TImageResource.Create(Data, Url.Ref);
  FKnown.Insert(Key, Result);
end;

{$I blink.icons.inc}

function TImageLoader.BrokenImage: TImageResource;
var
  Data: TBytes;
begin
  if FBrokenImage = nil then
  begin
    Data := nil;
    SetLength(Data, Length(kBrokenImageIcon));
    Move(kBrokenImageIcon, Data[0], Length(Data));
    FBrokenImage := TImageResource.Create(Data);
  end;
  Result := FBrokenImage;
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
