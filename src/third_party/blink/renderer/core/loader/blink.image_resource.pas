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
  Math, base.strings.string_view, base.strings.utf_string_conversions, blink.network_utils, blink.string_view,
  blink.qualified_name, blink.html_document_parser, blink.css_image_values, blink.css_primitive_value;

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

{ in pixels. False for percentages, and if there is no number }
function ReadSvgLength(const Text: UnicodeString; out Pixels: Single): Boolean;
const
  kUnits: array[0..6] of string = ('', 'px', 'pt', 'pc', 'mm', 'cm', 'in');
  kPixels: array[0..6] of Double = (1, 1, 96 / 72, 16, 96 / 25.4, 96 / 2.54, 96);
var
  S, UnitName: string;
  Settings: TFormatSettings;
  Value: Double;
  Count, I: SizeInt;
begin
  Result := False;
  S := Trim(string(Text));
  Count := Length(S);
  while (Count > 0) and not (S[Count] in ['0'..'9', '.']) do
    Dec(Count);
  UnitName := LowerCase(Copy(S, Count + 1, MaxInt));
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  if not TryStrToFloat(Copy(S, 1, Count), Value, Settings) or (Value < 0) then
    Exit;
  for I := 0 to High(kUnits) do
    if UnitName = kUnits[I] then
    begin
      Pixels := Value * kPixels[I];
      Exit(True);
    end;
end;

procedure TImageResource.ReadSvg;
var
  Text: RawByteString;
  Node: TNode;
  Parts: TStringArray;
  Settings: TFormatSettings;
  Width, Height: Double;

  function Attribute(const Name: UnicodeString): UnicodeString;
  begin
    Result := TElement(Node).GetAttribute(TQualifiedName.Create(TAtomicString.Create(Name))).Text;
  end;

begin
  SetLength(Text, Length(FData));
  if Text <> '' then
    Move(FData[0], Text[1], Length(Text));
  if Pos('<svg', Text) = 0 then
    Exit;
  Node := ParseHTMLDocument(UTF8ToUTF16(SV(Text)));
  while (Node <> nil) and not (Node.IsElementNode and (TElement(Node).LocalName.Text = 'svg')) do
    Node := NextElement(Node);
  if Node = nil then
    Exit;
  FIsBroken := False;
  FSizing.HasWidth := ReadSvgLength(Attribute('width'), FSizing.Width);
  FSizing.HasHeight := ReadSvgLength(Attribute('height'), FSizing.Height);
  if FSizing.HasWidth and FSizing.HasHeight then
  begin
    FSizing.RatioWidth := FSizing.Width;
    FSizing.RatioHeight := FSizing.Height;
    Exit;
  end;
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  Parts := string(Attribute('viewBox')).Split([' ', ',', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
  if (Length(Parts) = 4) and TryStrToFloat(Parts[2], Width, Settings) and TryStrToFloat(Parts[3], Height, Settings) and
    (Width > 0) and (Height > 0) then
  begin
    FSizing.RatioWidth := Width;
    FSizing.RatioHeight := Height;
  end;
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
