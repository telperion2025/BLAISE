{ blink.image_resource - the pictures of a page. After Chromium 150's
  third_party/blink/renderer/core/loader/resource/image_resource_content.*, core/svg/graphics/svg_image.* and
  core/style/style_image.*. Copyright 1999 Lars Knoll, 2004-2010 Apple Inc., 2006 Eric Seidel. Pascal version
  copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - A picture is there as soon as it is asked for.
  - The clock of one that moves is in here too, after core/loader/resource and
    platform/graphics/bitmap_image.cc. It only runs while somebody paints the picture. }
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

  { the clock of a picture that moves, and its frames }
  TMoviePlayer = class
  private
    FSource: TMovingImage;
    { one for each frame. They stay as long as this, as somebody may have kept a list of what to draw. Only their pixels
      come and go }
    FFrames: array of TPaintImage;
    { those that have pixels, the newest one last }
    FReady: array of LongInt;
    FNow: LongInt;
    { how often the last frame was reached, and when the next one is to be seen. IsStarted once it was painted }
    FRounds: LongInt;
    FNext: Double;
    FIsStarted: Boolean;
    function GoesOn: Boolean;
  public
    { frees Source at the end }
    constructor Create(Source: TMovingImage);
    destructor Destroy; override;
    { a frame has been drawn: others may have to go }
    procedure NoteReady(Index: LongInt);
    { which frame is to be seen at PictureTime }
    function Current: TPaintImage;
  end;

  TImageResource = class(TGarbageCollected)
  private
    FData: TBytes;
    FInfo: TImageInfo;
    FSizing: TNaturalSizing;
    FIsBroken: Boolean;
    { what comes of Data, once it is needed: as it is there, and turned }
    FRaw, FUpright: TPaintImage;
    { nil if it does not move. WasOpened: that is known }
    FMovie: TMoviePlayer;
    FWasOpened: Boolean;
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
      used longer than this. Of one that moves it is what is to be seen now, or with IsStill the first frame }
    function GetImage(const Size: TSizeF; Zoom: Single; IsStill: Boolean = False): IImage;
    property Data: TBytes read FData;
    property Info: TImageInfo read FInfo;
    property Sizing: TNaturalSizing read FSizing;
  end;

  TComesLater = function(const Url: TGURL): Boolean of object;

  TImageLoader = class(TGarbageCollected)
  private
    { by address }
    FKnown: THashMap<RawByteString, TImageResource>;
    { The last ones that style sheets have asked for, by the text of the address as it stands there. Elements that share
      a rule share the text as well, so looking whether it is the same memory is enough. This matters for pictures that
      are written into the style sheet: reading such an address takes as long as it is. FNextRecent is the place that is
      taken next. All of the pictures are in FKnown too, which keeps them. }
    FRecent: array[0..15] of record
      Text: UnicodeString;
      Image: TImageResource;
    end;
    FNextRecent: LongInt;
    FOnLoadImage: TLoadImage;
    FOnComesLater: TComesLater;
    { stands in for all that are on their way }
    FNotYet: TImageResource;
    FBrokenImage: TImageResource;
    FPixelRatio: Double;
  public
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function Load(const Url: TGURL): TImageResource;
    { nil if it was not asked for }
    function Find(const Url: TGURL): TImageResource;
    { what is shown instead of one that is broken }
    function BrokenImage: TImageResource;
    { one of CSS. nil if it is made, such as a gradient. Scale is how many of its pixels are one of CSS }
    function ImageOf(Value: TCSSValue; out Scale: Double): TImageResource;
    { how many pixels of the screen one of a style sheet has, for choosing from image-set() }
    property PixelRatio: Double read FPixelRatio write FPixelRatio;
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

  { one of those that a moving picture is made of }
  TFramePaintImage = class(TPaintImage)
  private
    FPlayer: TMoviePlayer;
    FIndex: LongInt;
  protected
    function Decode(Width, Height: LongInt): ISkImage; override;
  public
    constructor Create(Player: TMoviePlayer; Index: LongInt);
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

{ A photo may say that it was taken with the camera turned. From 5 on the orientations of EXIF lie on their side, so
  width and height change places. }
constructor TEncodedPaintImage.Create(const Data: TBytes; const Info: TImageInfo);
begin
  if Info.Orientation >= 5 then
    inherited Create(Info.Height, Info.Width)
  else
    inherited Create(Info.Width, Info.Height);
  FData := Data;
  FInfo := Info;
end;

{ Can be asked for a smaller size, which for JPEG is much less work. }
function TEncodedPaintImage.Decode(Width, Height: LongInt): ISkImage;
var
  Bitmap: TSkBitmap;
begin
  Result := nil;
  if DecodeImage(FData, FInfo, Width, Height, Bitmap) then
    Result := SkMakeImage(Bitmap);
end;

{ TFramePaintImage }

constructor TFramePaintImage.Create(Player: TMoviePlayer; Index: LongInt);
begin
  inherited Create(Player.FSource.Width, Player.FSource.Height);
  FPlayer := Player;
  FIndex := Index;
end;

function TFramePaintImage.Decode(Width, Height: LongInt): ISkImage;
begin
  Result := nil;
  if (Width <> Self.Width) or (Height <> Self.Height) then
    Exit;
  Result := SkMakeImage(FPlayer.FSource.Render(FIndex));
  FPlayer.NoteReady(FIndex);
end;

{ TMoviePlayer }

constructor TMoviePlayer.Create(Source: TMovingImage);
var
  I: LongInt;
begin
  inherited Create;
  FSource := Source;
  SetLength(FFrames, Source.Count);
  for I := 0 to High(FFrames) do
    FFrames[I] := TFramePaintImage.Create(Self, I);
end;

destructor TMoviePlayer.Destroy;
var
  I: LongInt;
begin
  for I := 0 to High(FFrames) do
    FFrames[I].Free;
  FSource.Free;
  inherited;
end;

{ A small picture keeps all its frames, so that each is drawn only once. Of a large one there is room for some only. }
procedure TMoviePlayer.NoteReady(Index: LongInt);
const
  kRoom = 16 * 1024 * 1024;
  { the frame before may be on the screen still }
  kLeast = 2;
var
  I: SizeInt;
  Bytes: Int64;
begin
  for I := High(FReady) downto 0 do
    if FReady[I] = Index then
      Delete(FReady, I, 1);
  Insert(Index, FReady, Length(FReady));
  Bytes := Int64(FSource.Width) * FSource.Height * 4;
  while (Length(FReady) > kLeast) and (Length(FReady) * Bytes > kRoom) do
  begin
    FFrames[FReady[0]].ForgetAll;
    Delete(FReady, 0, 1);
  end;
end;

{ is there anything to come after this frame? }
function TMoviePlayer.GoesOn: Boolean;
begin
  Result := (FSource.Plays = 0) or (FRounds < FSource.Plays);
end;

{ As ImageAnimationController in Chromium's cc/trees/image_animation_controller.cc: a frame is to be seen when all before
  it have had their time, however late the page was painted. }
function TMoviePlayer.Current: TPaintImage;
const
  { it was not seen for so long that it just goes on from where it is, in seconds }
  kTooLate = 300;
begin
  if not FIsStarted then
  begin
    FIsStarted := True;
    FNext := PictureTime + FSource.Duration(0) / 1000;
  end
  else if PictureTime - FNext > kTooLate then
    FNext := PictureTime + FSource.Duration(FNow) / 1000;
  while GoesOn and (PictureTime >= FNext) do
  begin
    FNow := (FNow + 1) mod Length(FFrames);
    FNext := FNext + FSource.Duration(FNow) / 1000;
    { the last frame of the last round stays }
    if FNow = High(FFrames) then
      Inc(FRounds);
  end;
  if GoesOn then
    NotePictureWait(FNext - PictureTime);
  Result := FFrames[FNow];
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

{ Fetches each pixel from where it is in the picture as it was taken. 2 to 8 are the numbers of EXIF. }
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

{ For pictures made of pixels, which always have a size. A drawing may only have a proportion, or nothing at all. }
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

{ Only the size is read at first; the pixels come when the picture is painted, which most pictures of a long page never
  are. }
constructor TImageResource.Create(const Data: TBytes; const Fragment: RawByteString);
begin
  inherited Create;
  FData := Data;
  if ReadImageInfo(Data, FInfo) then
    FSizing := TNaturalSizing.Create(FInfo.Width, FInfo.Height)
  else
  begin
    FIsBroken := True;
    { What is no picture made of pixels may be a drawing. The type that the server gives is not asked. }
    if FInfo.Kind = TImageKind.kUnknown then
      ReadSvg(Fragment);
  end;
end;

{ Stands for one that is still on its way. }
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
  FMovie.Free;
  inherited;
end;

{ Size and Zoom matter for drawings only, which are laid out anew for each size. }
function TImageResource.GetImage(const Size: TSizeF; Zoom: Single; IsStill: Boolean): IImage;
var
  Moving: TMovingImage;
  Frame: TPaintImage;
begin
  if FSvg <> nil then
    Exit(TSVGImage(FSvg).GetImage(Size, Zoom));
  if FIsBroken or (FInfo.Kind = TImageKind.kUnknown) then
    Exit(nil);
  if not FWasOpened and not IsStill then
  begin
    FWasOpened := True;
    Moving := OpenMovingImage(FData, FInfo);
    if Moving <> nil then
      FMovie := TMoviePlayer.Create(Moving);
  end;
  if (FMovie <> nil) and not IsStill then
  begin
    Frame := FMovie.Current;
    Exit(TBitmapImage.Create(Frame, Frame, 1, False));
  end;
  if FRaw = nil then
  begin
    FRaw := TEncodedPaintImage.Create(FData, FInfo);
    FUpright := FRaw;
    if FInfo.Orientation > 1 then
      FUpright := TTurnedPaintImage.Create(FRaw, FInfo.Orientation);
  end;
  Result := TBitmapImage.Create(FRaw, FUpright, FInfo.Orientation, False);
end;

{ Fragment is what comes after the # in the address: it can name a part of the drawing. }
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

{ Each address is only read once for a page. }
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
  { It is not entered under its address, so the next question for it finds out whether it has come. }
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

{ The small torn picture that is part of the browser. }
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

constructor TImageLoader.Create;
begin
  inherited Create;
  FPixelRatio := 1;
end;

{ For a value of CSS. image-set() names several for screens of different density, and Scale says how much too large the
  one chosen is. }
function TImageLoader.ImageOf(Value: TCSSValue; out Scale: Double): TImageResource;
var
  Option: TCSSImageSetOptionValue;
  Text: UnicodeString;
  I: LongInt;
begin
  Scale := 1;
  Result := nil;
  if Value is TCSSImageSetValue then
  begin
    Option := TCSSImageSetValue(Value).GetBestOption(FPixelRatio, nil);
    if Option = nil then
      Exit;
    Scale := Option.Resolution.ComputeDotsPerPixel(nil);
    Value := Option.Image;
  end;
  if not (Value is TCSSImageValue) then
    Exit;
  Text := TCSSImageValue(Value).UrlData.ResolvedUrl.Text;
  for I := 0 to High(FRecent) do
    if (Pointer(FRecent[I].Text) = Pointer(Text)) and (FRecent[I].Image <> nil) then
      Exit(FRecent[I].Image);
  Result := Load(TGURL.Create(SV(Text)));
  { one that is still on its way is asked for again next time }
  if (Result = nil) or (Result = FNotYet) then
    Exit;
  FRecent[FNextRecent].Text := Text;
  FRecent[FNextRecent].Image := Result;
  FNextRecent := (FNextRecent + 1) mod Length(FRecent);
end;

end.
