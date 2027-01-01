{ blink.fill_layer - one of the pictures of a background or a mask, with all that says where it lies. After Chromium
  150's third_party/blink/renderer/core/style/fill_layer.cc and core/css/resolver/css_to_style_map.cc.
  Copyright (C) 1999 Antti Koivisto, 2004, 2005, 2006, 2007, 2008 Apple Inc. and others, The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is different here: the
  layers are an array, made from the style each time they are drawn. }
unit blink.fill_layer;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.blend_mode, blink.computed_style, blink.css_value, blink.css_value_keywords, blink.image_resource, blink.length,
  blink.style_image;

type
  { the ones that stand further back cover more. kBorderAreaText: both border-area and text }
  TFillBox = (kBorderFill, kPaddingFill, kContentFill, kTextFill, kBorderAreaFill, kBorderAreaTextFill, kFillBoxFill,
    kStrokeBoxFill, kViewBoxFill, kNoClipFill);
  TFillSizeType = (kSizeLength, kSizeContain, kSizeCover);

  TFillLayer = record
    IsMask: Boolean;
    { there is another one behind it }
    HasNext: Boolean;
    Image: TStyleImage;
    { PositionX is counted from the right if IsFromRight }
    PositionX, PositionY: TLength;
    IsFromRight, IsFromBottom: Boolean;
    { kRepeat, kNoRepeat, kRound and kSpace }
    RepeatX, RepeatY: TCSSValueID;
    SizeType: TFillSizeType;
    Width, Height: TLength;
    Clip, Origin: TFillBox;
    { of it and all behind it }
    ClipMax: TFillBox;
    { kScroll, kFixed or kLocal }
    Attachment: TCSSValueID;
    { how it goes with what is behind it }
    Blend: TSkBlendMode;
    { for a mask, whether it counts how bright it is: kLuminance, kAlpha or kMatchSource }
    MaskMode: TCSSValueID;
    { and url(#name) if it is an element mask of an svg; or else nil }
    SVGMask: TCSSValue;
    function ImageTiles: Boolean;
    { nothing behind it can be seen through it }
    function ImageOccludesNextLayers: Boolean;
    function ClipOccludesNextLayers: Boolean; inline;
    { for a mask that is added to the next ones, and for each background }
    function IsPlacedOver: Boolean;
  end;
  { the first one is on top }
  TFillLayers = array of TFillLayer;

function BackgroundLayersOf(Style: TComputedStyle; Images: TImageLoader): TFillLayers;
function MaskLayersOf(Style: TComputedStyle; Images: TImageLoader): TFillLayers;
{ of mix-blend-mode and background-blend-mode }
function BlendModeOf(Word: TCSSValueID): TSkBlendMode;

implementation

uses
  blink.css_image_values, blink.css_values, blink.layout_style;

type
  Kw = TCSSValueID;

{ Of background-blend-mode. }
function BlendModeOf(Word: TCSSValueID): TSkBlendMode;
begin
  case Word of
    Kw.kMultiply: Result := kSkBlendMultiply;
    Kw.kScreen: Result := kSkBlendScreen;
    Kw.kOverlay: Result := kSkBlendOverlay;
    Kw.kDarken: Result := kSkBlendDarken;
    Kw.kLighten: Result := kSkBlendLighten;
    Kw.kColorDodge: Result := kSkBlendColorDodge;
    Kw.kColorBurn: Result := kSkBlendColorBurn;
    Kw.kHardLight: Result := kSkBlendHardLight;
    Kw.kSoftLight: Result := kSkBlendSoftLight;
    Kw.kDifference: Result := kSkBlendDifference;
    Kw.kExclusion: Result := kSkBlendExclusion;
    Kw.kHue: Result := kSkBlendHue;
    Kw.kSaturation: Result := kSkBlendSaturation;
    Kw.kColor: Result := kSkBlendColor;
    Kw.kLuminosity: Result := kSkBlendLuminosity;
    Kw.kPlusLighter: Result := kSkBlendPlus;
  else
    Result := kSkBlendSrcOver;
  end;
end;

{ of a mask on those behind it }
function CompositeModeOf(Word: TCSSValueID): TSkBlendMode;
begin
  case Word of
    Kw.kClear: Result := kSkBlendClear;
    Kw.kCopy: Result := kSkBlendSrc;
    Kw.kSourceIn, Kw.kIntersect: Result := kSkBlendSrcIn;
    Kw.kSourceOut, Kw.kSubtract: Result := kSkBlendSrcOut;
    Kw.kSourceAtop: Result := kSkBlendSrcATop;
    Kw.kDestinationOver: Result := kSkBlendDstOver;
    Kw.kDestinationIn: Result := kSkBlendDstIn;
    Kw.kDestinationOut: Result := kSkBlendDstOut;
    Kw.kDestinationAtop: Result := kSkBlendDstATop;
    Kw.kXor, Kw.kExclude: Result := kSkBlendXor;
    Kw.kPlusLighter: Result := kSkBlendPlus;
  else
    Result := kSkBlendSrcOver;
  end;
end;

{ Of background-clip, background-origin and the same for masks. }
function FillBoxOf(Value: TCSSValue): TFillBox;
begin
  if Value is TCSSValuePair then
    Exit(kBorderAreaTextFill);
  Result := kBorderFill;
  if Value is TCSSIdentifierValue then
    case TCSSIdentifierValue(Value).ValueID of
      Kw.kPaddingBox, Kw.kPadding: Result := kPaddingFill;
      Kw.kContentBox, Kw.kContent: Result := kContentFill;
      Kw.kText: Result := kTextFill;
      Kw.kBorderArea: Result := kBorderAreaFill;
      Kw.kFillBox: Result := kFillBoxFill;
      Kw.kStrokeBox: Result := kStrokeBoxFill;
      Kw.kViewBox: Result := kViewBoxFill;
      Kw.kNoClip: Result := kNoClipFill;
    end;
end;

{ The larger of the two. }
function EnclosingFillBox(A, B: TFillBox): TFillBox;

  function IsOne(Box: TFillBox): Boolean;
  begin
    Result := (A = Box) or (B = Box);
  end;

begin
  if IsOne(kNoClipFill) then
    Result := kNoClipFill
  else if IsOne(kViewBoxFill) then
    Result := kViewBoxFill
  else if IsOne(kStrokeBoxFill) then
    Result := kStrokeBoxFill
  else if IsOne(kBorderFill) or IsOne(kTextFill) or IsOne(kBorderAreaFill) or IsOne(kBorderAreaTextFill) then
    Result := kBorderFill
  else if IsOne(kPaddingFill) then
    Result := kPaddingFill
  else if IsOne(kFillBoxFill) then
    Result := kFillBoxFill
  else
    Result := kContentFill;
end;

{ The keyword, or IfOther if it is something else. }
function WordOf(Value: TCSSValue; IfOther: TCSSValueID): TCSSValueID;
begin
  if Value is TCSSIdentifierValue then
    Result := TCSSIdentifierValue(Value).ValueID
  else
    Result := IfOther;
end;

{ Such as "center", "20%" or "right 10px". }
procedure TakePosition(Value: TCSSValue; Zoom: Single; out Position: TLength; out IsFromEnd: Boolean);
var
  Word: TCSSValueID;
begin
  IsFromEnd := False;
  if Value is TCSSValuePair then
  begin
    Word := WordOf(TCSSValuePair(Value).First, Kw.kLeft);
    IsFromEnd := (Word = Kw.kRight) or (Word = Kw.kBottom);
    Value := TCSSValuePair(Value).Second;
  end;
  if Value is TCSSWideKeywordValue then
    Position := TLength.FromPercent(0)
  else if Value is TCSSIdentifierValue then
    case TCSSIdentifierValue(Value).ValueID of
      Kw.kCenter: Position := TLength.FromPercent(50);
      Kw.kRight, Kw.kBottom: Position := TLength.FromPercent(100);
    else
      Position := TLength.FromPercent(0);
    end
  else
    Position := ComputedLength(Value, Zoom);
end;

{ A keyword here can only be auto. }
function LengthOrAuto(Value: TCSSValue; Zoom: Single): TLength;
begin
  if Value is TCSSIdentifierValue then
    Result := TLength.Create(TLengthType.kAuto)
  else
    Result := ComputedLength(Value, Zoom);
end;

{ Of background-size. With a single length the height is auto. }
procedure TakeSize(var Layer: TFillLayer; Value: TCSSValue; Zoom: Single);
begin
  Layer.SizeType := kSizeLength;
  Layer.Width := TLength.Create(TLengthType.kAuto);
  Layer.Height := Layer.Width;
  if IsWordValue(Value, Kw.kContain) then
    Layer.SizeType := kSizeContain
  else if IsWordValue(Value, Kw.kCover) then
    Layer.SizeType := kSizeCover
  else if Value is TCSSValuePair then
  begin
    Layer.Width := LengthOrAuto(TCSSValuePair(Value).First, Zoom);
    Layer.Height := LengthOrAuto(TCSSValuePair(Value).Second, Zoom);
  end
  else if (Value <> nil) and not (Value is TCSSWideKeywordValue) then
    Layer.Width := LengthOrAuto(Value, Zoom);
end;

{ Of background-repeat. }
procedure TakeRepeat(var Layer: TFillLayer; Value: TCSSValue);
begin
  Layer.RepeatX := Kw.kRepeat;
  Layer.RepeatY := Kw.kRepeat;
  if Value is TCSSRepeatStyleValue then
  begin
    Layer.RepeatX := TCSSRepeatStyleValue(Value).X;
    Layer.RepeatY := TCSSRepeatStyleValue(Value).Y;
  end
  else if Value is TCSSIdentifierValue then
  begin
    Layer.RepeatX := TCSSIdentifierValue(Value).ValueID;
    Layer.RepeatY := Layer.RepeatX;
  end;
end;

{ In a list, what a shorthand left out is initial }
function ItemOf(Value: TCSSValue; Index: LongInt): TCSSValue;
begin
  if (Value is TCSSValueList) and (TCSSValueList(Value).Separator = TCSSValueListSeparator.kComma) then
    Result := TCSSValueList(Value)[Index mod TCSSValueList(Value).Count]
  else
    Result := Value;
end;

{ How many layers a list has. }
function CountOf(Value: TCSSValue): LongInt;
begin
  if (Value is TCSSValueList) and (TCSSValueList(Value).Separator = TCSSValueListSeparator.kComma) then
    Result := TCSSValueList(Value).Count
  else
    Result := 1;
end;

{ ClipMax is the largest box of a layer and those behind it. }
procedure FinishLayers(var Layers: TFillLayers);
var
  I: LongInt;
begin
  for I := High(Layers) downto 0 do
  begin
    Layers[I].HasNext := I < High(Layers);
    Layers[I].ClipMax := Layers[I].Clip;
    if Layers[I].HasNext then
      Layers[I].ClipMax := EnclosingFillBox(Layers[I].Clip, Layers[I + 1].ClipMax);
  end;
end;

{ There are as many layers as background-image has pictures. The other lists start again from the beginning if they are
  too short. The first layer lies in front. }
function BackgroundLayersOf(Style: TComputedStyle; Images: TImageLoader): TFillLayers;
var
  I: LongInt;
  Zoom: Single;
  Item: TCSSValue;
begin
  Result := nil;
  Zoom := Style.EffectiveZoom;
  SetLength(Result, CountOf(Style.BackgroundImage));
  for I := 0 to High(Result) do
  begin
    Result[I].IsMask := False;
    Result[I].Image := TStyleImage.Create(ItemOf(Style.BackgroundImage, I), Images);
    TakePosition(ItemOf(Style.BackgroundPositionX, I), Zoom, Result[I].PositionX, Result[I].IsFromRight);
    TakePosition(ItemOf(Style.BackgroundPositionY, I), Zoom, Result[I].PositionY, Result[I].IsFromBottom);
    TakeRepeat(Result[I], ItemOf(Style.BackgroundRepeat, I));
    TakeSize(Result[I], ItemOf(Style.BackgroundSize, I), Zoom);
    Result[I].Clip := FillBoxOf(ItemOf(Style.BackgroundClip, I));
    { This is the only box whose initial value is not the border. }
    Item := ItemOf(Style.BackgroundOrigin, I);
    if Item is TCSSWideKeywordValue then
      Result[I].Origin := kPaddingFill
    else
      Result[I].Origin := FillBoxOf(Item);
    Result[I].Attachment := WordOf(ItemOf(Style.BackgroundAttachment, I), Kw.kScroll);
    Result[I].Blend := BlendModeOf(WordOf(ItemOf(Style.BackgroundBlendMode, I), Kw.kNormal));
    Result[I].MaskMode := Kw.kAlpha;
  end;
  FinishLayers(Result);
end;

{ The same for masks. }
function MaskLayersOf(Style: TComputedStyle; Images: TImageLoader): TFillLayers;
var
  I: LongInt;
  Zoom: Single;
begin
  Result := nil;
  Zoom := Style.EffectiveZoom;
  SetLength(Result, CountOf(Style.MaskImage));
  for I := 0 to High(Result) do
  begin
    Result[I].IsMask := True;
    Result[I].Image := TStyleImage.Create(ItemOf(Style.MaskImage, I), Images);
    { url(#name) can mean a <mask> of this page. }
    if (ItemOf(Style.MaskImage, I) is TCSSURIValue) and TCSSURIValue(ItemOf(Style.MaskImage, I)).UrlData.IsLocal then
      Result[I].SVGMask := ItemOf(Style.MaskImage, I);
    TakePosition(ItemOf(Style.WebkitMaskPositionX, I), Zoom, Result[I].PositionX, Result[I].IsFromRight);
    TakePosition(ItemOf(Style.WebkitMaskPositionY, I), Zoom, Result[I].PositionY, Result[I].IsFromBottom);
    TakeRepeat(Result[I], ItemOf(Style.MaskRepeat, I));
    TakeSize(Result[I], ItemOf(Style.MaskSize, I), Zoom);
    Result[I].Clip := FillBoxOf(ItemOf(Style.MaskClip, I));
    Result[I].Origin := FillBoxOf(ItemOf(Style.MaskOrigin, I));
    Result[I].Attachment := Kw.kScroll;
    Result[I].Blend := CompositeModeOf(WordOf(ItemOf(Style.MaskComposite, I), Kw.kAdd));
    Result[I].MaskMode := WordOf(ItemOf(Style.MaskMode, I), Kw.kMatchSource);
  end;
  FinishLayers(Result);
end;

{ TFillLayer }

function TFillLayer.ImageTiles: Boolean;
begin
  Result := ((RepeatX = Kw.kRepeat) or (RepeatX = Kw.kRound)) and ((RepeatY = Kw.kRepeat) or (RepeatY = Kw.kRound));
end;

{ Then what lies behind need not be drawn. }
function TFillLayer.ImageOccludesNextLayers: Boolean;
begin
  if Image.IsNone or not Image.CanRender or not ImageTiles then
    Exit(False);
  if Blend = kSkBlendSrcOver then
    Result := Image.IsKnownToBeOpaque
  else
    Result := IsMask and ((Blend = kSkBlendClear) or (Blend = kSkBlendSrc));
end;

function TFillLayer.ClipOccludesNextLayers: Boolean;
begin
  Result := Clip = ClipMax;
end;

{ Is it simply drawn on top of the others? }
function TFillLayer.IsPlacedOver: Boolean;
begin
  Result := not IsMask or (Blend = kSkBlendSrcOver);
end;

end.
