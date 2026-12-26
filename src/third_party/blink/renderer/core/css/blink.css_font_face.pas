{ blink.css_font_face - the fonts of @font-face: what the rule says, where the
  font is and whether it is there yet, and those of one family that differ only
  in their characters. After Chromium 150's third_party/blink/renderer/core/
  css/font_face.*, css_font_face.*, css_font_face_source.*,
  local_font_face_source.*, remote_font_face_source.*, css_custom_font_data.h
  and css_segmented_font_face.*. Copyright (C) 2007, 2008, 2011 Apple Inc.,
  2013 Google Inc. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see licences/blink-apple.txt and LICENSE.

  What is different here:
  - FontFace and CSSFontFace are one, as there are no scripts yet.
  - Fonts that are needed wait in a list until the program has time to load
    them. So nothing changes while text is shaped.
  - There is no clock: a font is waited for however long it takes.
  - Two rules with the same address share the font. }
unit blink.css_font_face;

{$mode delphi}{$H+}

interface

uses
  SysUtils, url.gurl, blink.heap, blink.hash_map, blink.atomic_string, blink.css_value, blink.css_length_resolver,
  blink.css_property_value_set, blink.style_rule, blink.unicode_range_set, blink.font_description,
  blink.font_selection_types, blink.simple_font_data, blink.font_custom_platform_data, blink.font;

type
  TFontFaceStatus = (kUnloaded, kLoading, kLoaded, kError);

  { how text looks while the font is loading: it is not there, or in another font }
  TFontDisplay = (kDisplayAuto, kDisplayBlock, kDisplaySwap, kDisplayFallback, kDisplayOptional);

  { False if it cannot be had }
  TLoadFont = function(const Url: TGURL; out Data: TBytes): Boolean of object;

  TFontFace = class;
  TCSSSegmentedFontFace = class;

  { one of src }
  TCSSFontFaceSource = class(TGarbageCollected)
  private
    FFontData: THashMap<RawByteString, TSimpleFontData>;
  protected
    function CreateFontData(const Description: TFontDescription;
      const Capabilities: TFontSelectionCapabilities): TSimpleFontData; virtual; abstract;
  public
    procedure Trace(Visitor: TVisitor); override;
    function IsLoading: Boolean; virtual;
    function IsLoaded: Boolean; virtual;
    { it was not found, or is no font }
    function IsValid: Boolean; virtual;
    function IsLocal: Boolean; virtual;
    function IsPendingDataUrl: Boolean; virtual;
    procedure BeginLoadIfNeeded; virtual;
    { nil if it cannot be used; some other font as long as it is loading }
    function GetFontData(const Description: TFontDescription;
      const Capabilities: TFontSelectionCapabilities): TSimpleFontData;
  end;

  { local(): a font of the computer }
  TLocalFontFaceSource = class(TCSSFontFaceSource)
  private
    FName: UnicodeString;
  protected
    function CreateFontData(const Description: TFontDescription;
      const Capabilities: TFontSelectionCapabilities): TSimpleFontData; override;
  public
    constructor Create(const Name: UnicodeString);
    function IsValid: Boolean; override;
    function IsLocal: Boolean; override;
  end;

  TFontLoader = class;

  { url() }
  TRemoteFontFaceSource = class(TCSSFontFaceSource)
  private
    FFace: TFontFace;
    FLoader: TFontLoader;
    FUrl: TGURL;
    FData: TFontCustomPlatformData;
    FIsFinished, FIsWaiting: Boolean;
    procedure Finish(Data: TFontCustomPlatformData);
  protected
    function CreateFontData(const Description: TFontDescription;
      const Capabilities: TFontSelectionCapabilities): TSimpleFontData; override;
  public
    constructor Create(Face: TFontFace; Loader: TFontLoader; const Url: TGURL);
    procedure Trace(Visitor: TVisitor); override;
    function IsLoading: Boolean; override;
    function IsLoaded: Boolean; override;
    function IsValid: Boolean; override;
    function IsPendingDataUrl: Boolean; override;
    procedure BeginLoadIfNeeded; override;
  end;

  { the fonts that are waited for, and those that have come }
  TFontLoader = class(TGarbageCollected)
  private
    FWaiting: TArray<TRemoteFontFaceSource>;
    { by address. nil: it cannot be had }
    FKnown: THashMap<RawByteString, TFontCustomPlatformData>;
    FSelector: TFontSelector;
    FOnLoadFont: TLoadFont;
    function GetHasWaiting: Boolean;
  public
    procedure Trace(Visitor: TVisitor); override;
    { Afterwards text must be shaped again. Not while text is being shaped }
    procedure LoadWaiting;
    property HasWaiting: Boolean read GetHasWaiting;
    { is told of the new fonts }
    property Selector: TFontSelector read FSelector write FSelector;
    property OnLoadFont: TLoadFont read FOnLoadFont write FOnLoadFont;
  end;

  { one @font-face }
  TFontFace = class(TGarbageCollected)
  private
    FFamily: TAtomicString;
    FLayerOrder: Word;
    FStatus: TFontFaceStatus;
    FDisplay: TFontDisplay;
    FCapabilities: TFontSelectionCapabilities;
    FRanges: TUnicodeRangeSet;
    FFeatures: TFontFeatureSettings;
    FVariations: TFontVariationSettings;
    FMetrics: TFontMetricsOverride;
    FSizeAdjust: Single;
    { the first that is not known to be of no use is the one in use }
    FSources: TArray<TCSSFontFaceSource>;
    FSegmented: TArray<TCSSSegmentedFontFace>;
    procedure DropSource;
    procedure FontLoaded(Source: TCSSFontFaceSource);
    procedure Load;
  public
    { nil if the rule is of no use. A rule in a layer with a higher order wins }
    class function FromRule(Rule: TStyleRuleFontFace; LayerOrder: Word; Loader: TFontLoader;
      Resolver: TCSSLengthResolver): TFontFace; static;
    procedure Trace(Visitor: TVisitor); override;
    { False if there is no source left }
    function IsValid: Boolean;
    function GetFontData(const Description: TFontDescription): TSimpleFontData;
    { is it for the first letter of Text, or are these its characters? Then it begins to load }
    function MaybeLoadFont(const Text: UnicodeString): Boolean; overload;
    function MaybeLoadFont(Range: TFontDataForRangeSet): Boolean; overload;
    property Family: TAtomicString read FFamily;
    property Status: TFontFaceStatus read FStatus;
    property Display: TFontDisplay read FDisplay;
    property Capabilities: TFontSelectionCapabilities read FCapabilities;
    property Ranges: TUnicodeRangeSet read FRanges;
    property LayerOrder: Word read FLayerOrder;
  end;

  { all of a family with the same width, slope and weight }
  TCSSSegmentedFontFace = class(TGarbageCollected)
  private
    FCapabilities: TFontSelectionCapabilities;
    { of two that have a character the later one counts }
    FFaces: TArray<TFontFace>;
    FFontData: THashMap<RawByteString, TSegmentedFontData>;
    procedure FontFaceInvalidated;
  public
    constructor Create(const Capabilities: TFontSelectionCapabilities);
    procedure Trace(Visitor: TVisitor); override;
    function IsValid: Boolean;
    procedure AddFontFace(Face: TFontFace);
    function GetFontData(const Description: TFontDescription): TFontData;
    procedure WillUseFontData(const Text: UnicodeString);
    procedure WillUseRange(Range: TFontDataForRangeSet);
    property Capabilities: TFontSelectionCapabilities read FCapabilities;
  end;

implementation

uses
  Math, base.strings.string_view, base.base64, blink.string_view, blink.string_functions, blink.optional,
  blink.css_property_names, blink.css_value_keywords, blink.css_values, blink.css_primitive_value,
  blink.css_font_face_values, blink.font_cache, blink.font_size_functions, blink.font_builder;

type
  P = TCSSPropertyID;
  Kw = TCSSValueID;

  { the font that stands in until the right one is there }
  TCSSCustomFontData = class(TCustomFontData)
  private
    FSource: TCSSFontFaceSource;
    FIsVisible, FIsLoading: Boolean;
  public
    constructor Create(Source: TCSSFontFaceSource; IsVisible: Boolean);
    procedure Trace(Visitor: TVisitor); override;
    procedure BeginLoadIfNeeded; override;
    function IsLoading: Boolean; override;
    function IsLoadingFallback: Boolean; override;
    function ShouldSkipDrawing: Boolean; override;
    function IsPendingDataUrl: Boolean; override;
  end;

{ --- TCSSCustomFontData --- }

constructor TCSSCustomFontData.Create(Source: TCSSFontFaceSource; IsVisible: Boolean);
begin
  FSource := Source;
  FIsVisible := IsVisible;
  FIsLoading := Source.IsLoading;
end;

procedure TCSSCustomFontData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FSource);
  inherited;
end;

procedure TCSSCustomFontData.BeginLoadIfNeeded;
begin
  if FIsLoading then Exit;
  FIsLoading := True;
  FSource.BeginLoadIfNeeded;
end;

function TCSSCustomFontData.IsLoading: Boolean;
begin
  Result := FIsLoading;
end;

function TCSSCustomFontData.IsLoadingFallback: Boolean;
begin
  Result := True;
end;

function TCSSCustomFontData.ShouldSkipDrawing: Boolean;
begin
  Result := not FIsVisible and FIsLoading;
end;

function TCSSCustomFontData.IsPendingDataUrl: Boolean;
begin
  Result := FSource.IsPendingDataUrl;
end;

{ --- TCSSFontFaceSource --- }

procedure TCSSFontFaceSource.Trace(Visitor: TVisitor);
var Entry: THashMap<RawByteString, TSimpleFontData>.PEntry;
begin
  for Entry in FFontData do Visitor.Trace(Entry.Value);
  inherited;
end;

function TCSSFontFaceSource.IsLoading: Boolean;
begin
  Result := False;
end;

function TCSSFontFaceSource.IsLoaded: Boolean;
begin
  Result := True;
end;

function TCSSFontFaceSource.IsValid: Boolean;
begin
  Result := True;
end;

function TCSSFontFaceSource.IsLocal: Boolean;
begin
  Result := False;
end;

function TCSSFontFaceSource.IsPendingDataUrl: Boolean;
begin
  Result := False;
end;

procedure TCSSFontFaceSource.BeginLoadIfNeeded;
begin
end;

function TCSSFontFaceSource.GetFontData(const Description: TFontDescription;
  const Capabilities: TFontSelectionCapabilities): TSimpleFontData;
var Key: RawByteString; Entry: THashMap<RawByteString, TSimpleFontData>.PEntry;
begin
  if not IsValid then Exit(nil);
  Key := FontCacheKey(Description);
  Entry := FFontData.Find(Key);
  if Entry <> nil then Exit(Entry.Value);
  Result := CreateFontData(Description, Capabilities);
  FFontData.Insert(Key, Result);
end;

{ --- TLocalFontFaceSource --- }

constructor TLocalFontFaceSource.Create(const Name: UnicodeString);
begin
  FName := Name;
end;

function TLocalFontFaceSource.IsValid: Boolean;
begin
  Result := (FontCache.FontManager <> nil) and (FontCache.FontManager.MatchUniqueName(FName) <> nil);
end;

function TLocalFontFaceSource.IsLocal: Boolean;
begin
  Result := True;
end;

function TLocalFontFaceSource.CreateFontData(const Description: TFontDescription;
  const Capabilities: TFontSelectionCapabilities): TSimpleFontData;
begin
  Result := TSimpleFontData.Create(TFontCustomPlatformData.Create(FontCache.FontManager.MatchUniqueName(FName)).
    GetFontPlatformData(Description, Capabilities));
end;

{ --- TRemoteFontFaceSource --- }

constructor TRemoteFontFaceSource.Create(Face: TFontFace; Loader: TFontLoader; const Url: TGURL);
var Entry: THashMap<RawByteString, TFontCustomPlatformData>.PEntry;
begin
  FFace := Face;
  FLoader := Loader;
  FUrl := Url;
  Entry := Loader.FKnown.Find(Url.PossiblyInvalidSpec);
  if Entry = nil then Exit;
  FIsFinished := True;
  FData := Entry.Value;
end;

procedure TRemoteFontFaceSource.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FFace);
  Visitor.Trace(FLoader);
  Visitor.Trace(FData);
  inherited;
end;

function TRemoteFontFaceSource.IsLoading: Boolean;
begin
  Result := FIsWaiting;
end;

function TRemoteFontFaceSource.IsLoaded: Boolean;
begin
  Result := FIsFinished;
end;

function TRemoteFontFaceSource.IsValid: Boolean;
begin
  Result := not FIsFinished or (FData <> nil);
end;

function TRemoteFontFaceSource.IsPendingDataUrl: Boolean;
begin
  Result := not FIsFinished and FUrl.SchemeIs('data');
end;

procedure TRemoteFontFaceSource.BeginLoadIfNeeded;
begin
  if FIsFinished or FIsWaiting then Exit;
  FIsWaiting := True;
  Insert(Self, FLoader.FWaiting, Length(FLoader.FWaiting));
  if FFace.FStatus = kUnloaded then FFace.FStatus := kLoading;
end;

procedure TRemoteFontFaceSource.Finish(Data: TFontCustomPlatformData);
begin
  FIsWaiting := False;
  FIsFinished := True;
  FData := Data;
  { these were made of the font that stood in }
  FFontData.Clear;
  FFace.FontLoaded(Self);
end;

function TRemoteFontFaceSource.CreateFontData(const Description: TFontDescription;
  const Capabilities: TFontSelectionCapabilities): TSimpleFontData;
var StandIn: TSimpleFontData;
begin
  if FIsFinished then
    Exit(TSimpleFontData.Create(FData.GetFontPlatformData(Description, Capabilities), TCustomFontData.Create));
  StandIn := FontCache.GetLastResortFallbackFont(Description);
  if StandIn = nil then Exit(nil);
  Result := TSimpleFontData.Create(StandIn.PlatformData, TCSSCustomFontData.Create(Self,
    FFace.Display in [kDisplaySwap, kDisplayOptional]));
end;

{ --- TFontLoader --- }

procedure TFontLoader.Trace(Visitor: TVisitor);
var Source: TRemoteFontFaceSource; Entry: THashMap<RawByteString, TFontCustomPlatformData>.PEntry;
begin
  for Source in FWaiting do Visitor.Trace(Source);
  for Entry in FKnown do Visitor.Trace(Entry.Value);
  Visitor.Trace(FSelector);
  inherited;
end;

function TFontLoader.GetHasWaiting: Boolean;
begin
  Result := FWaiting <> nil;
end;

{ data:, which nobody needs to load }
function ReadDataUrl(const Url: TGURL; out Data: TBytes): Boolean;
var Text, Bytes: RawByteString; Comma, I, Count: LongInt; IsBase64: Boolean;

  function Digit(C: AnsiChar): LongInt;
  begin
    case C of
      '0'..'9': Result := Ord(C) - Ord('0');
      'A'..'F': Result := Ord(C) - Ord('A') + 10;
      'a'..'f': Result := Ord(C) - Ord('a') + 10;
      else Result := -1;
    end;
  end;

begin
  Data := nil;
  Text := Url.GetContent;
  Comma := Pos(',', Text);
  if Comma = 0 then Exit(False);
  IsBase64 := Pos(';base64,', LowerCase(Copy(Text, 1, Comma))) > 0;
  Delete(Text, 1, Comma);
  SetLength(Bytes, Length(Text));
  I := 1;
  Count := 0;
  while I <= Length(Text) do
  begin
    Inc(Count);
    if (Text[I] = '%') and (I + 2 <= Length(Text)) and (Digit(Text[I + 1]) >= 0) and (Digit(Text[I + 2]) >= 0) then
    begin
      Bytes[Count] := AnsiChar(Digit(Text[I + 1]) * 16 + Digit(Text[I + 2]));
      Inc(I, 3);
    end
    else
    begin
      Bytes[Count] := Text[I];
      Inc(I);
    end;
  end;
  SetLength(Bytes, Count);
  if IsBase64 and not Base64Decode(SV(Bytes), Bytes, TBase64DecodePolicy.kForgiving) then Exit(False);
  Result := Bytes <> '';
  if not Result then Exit;
  SetLength(Data, Length(Bytes));
  Move(Bytes[1], Data[0], Length(Bytes));
end;

procedure TFontLoader.LoadWaiting;
var
  Sources: TArray<TRemoteFontFaceSource>;
  Source: TRemoteFontFaceSource;
  Data: TBytes;
  Font: TFontCustomPlatformData;
  Key: RawByteString;
  IsThere: Boolean;
begin
  while FWaiting <> nil do
  begin
    Sources := FWaiting;
    { a font that is not found may lead to the next of its rule }
    FWaiting := nil;
    for Source in Sources do
    begin
      Key := Source.FUrl.PossiblyInvalidSpec;
      if FKnown.Contains(Key) then Font := FKnown.At(Key)
      else
      begin
        Data := nil;
        if Source.FUrl.SchemeIs('data') then IsThere := ReadDataUrl(Source.FUrl, Data)
        else IsThere := Source.FUrl.IsValid and Assigned(FOnLoadFont) and FOnLoadFont(Source.FUrl, Data);
        if IsThere then Font := TFontCustomPlatformData.FromBytes(Data) else Font := nil;
        FKnown.Insert(Key, Font);
      end;
      Source.Finish(Font);
    end;
  end;
  if FSelector <> nil then FSelector.FallbackMap.FontsNeedUpdate(kFontFaceLoaded);
end;

{ --- TFontFace --- }

function WordOf(Value: TCSSValue): TCSSValueID; inline;
begin
  if Value is TCSSIdentifierValue then Result := TCSSIdentifierValue(Value).ValueID else Result := Kw.kInvalid;
end;

{ False if one of them says nothing that makes sense: then none of them counts }
function ReadCapabilities(Properties: TCSSPropertyValueSet; Resolver: TCSSLengthResolver;
  var Capabilities: TFontSelectionCapabilities): Boolean;

  function Same(const Value: TFontSelectionValue; IsAuto: Boolean = False): TFontSelectionRange;
  begin
    Result := TFontSelectionRange.Create(Value, Value, IsAuto);
  end;

  { one number or two, the smaller one of which goes first }
  function Numbers(Value: TCSSValue; Lowest, Highest: Double; out Range: TFontSelectionRange): Boolean;
  var From, To_: Single; List: TCSSValueList;

    function Number(Item: TCSSValue; out N: Single): Boolean;
    begin
      if not (Item is TCSSPrimitiveValue) then Exit(False);
      N := TCSSPrimitiveValue(Item).ComputeValueInCanonicalUnit(Resolver);
      Result := not IsNan(N) and (N >= Lowest) and (N <= Highest);
    end;

  begin
    if Value is TCSSValueList then
    begin
      List := TCSSValueList(Value);
      if (List.Count <> 2) or not Number(List[0], From) or not Number(List[1], To_) then Exit(False);
    end
    else
    begin
      if not Number(Value, From) then Exit(False);
      To_ := From;
    end;
    Range := TFontSelectionRange.Create(TFontSelectionValue.Create(Min(From, To_)),
      TFontSelectionValue.Create(Max(From, To_)), False);
    Result := True;
  end;

var Value: TCSSValue; List: TCSSValueList; Range: TFontSelectionRange; Angles: TCSSValueList; I: SizeInt;
begin
  Result := False;
  Value := Properties.GetPropertyCSSValue(P.kFontStretch);
  if Value <> nil then
    case WordOf(Value) of
      Kw.kUltraCondensed: Capabilities.Width := Same(kUltraCondensedWidthValue);
      Kw.kExtraCondensed: Capabilities.Width := Same(kExtraCondensedWidthValue);
      Kw.kCondensed: Capabilities.Width := Same(kCondensedWidthValue);
      Kw.kSemiCondensed: Capabilities.Width := Same(kSemiCondensedWidthValue);
      Kw.kSemiExpanded: Capabilities.Width := Same(kSemiExpandedWidthValue);
      Kw.kExpanded: Capabilities.Width := Same(kExpandedWidthValue);
      Kw.kExtraExpanded: Capabilities.Width := Same(kExtraExpandedWidthValue);
      Kw.kUltraExpanded: Capabilities.Width := Same(kUltraExpandedWidthValue);
      Kw.kInvalid:
        begin
          if not Numbers(Value, -Infinity, Infinity, Range) then Exit;
          Capabilities.Width := Range;
        end;
    end;
  Value := Properties.GetPropertyCSSValue(P.kFontStyle);
  if Value <> nil then
    case WordOf(Value) of
      Kw.kNormal: Capabilities.Slope := Same(kNormalSlopeValue);
      Kw.kItalic, Kw.kOblique: Capabilities.Slope := Same(kItalicSlopeValue);
      Kw.kInvalid:
        if Value is TCSSFontStyleRangeValue then
        begin
          List := TCSSValueList(Value);
          Angles := TCSSValueList.CreateSpaceSeparated;
          for I := 1 to List.Count - 1 do Angles.Append(List[I]);
          if Angles.Count = 1 then Value := Angles[0] else Value := Angles;
          if not Numbers(Value, -Infinity, Infinity, Range) then Exit;
          Capabilities.Slope := Range;
        end;
    end;
  Value := Properties.GetPropertyCSSValue(P.kFontWeight);
  if Value <> nil then
    case WordOf(Value) of
      Kw.kNormal: Capabilities.Weight := Same(kNormalWeightValue);
      Kw.kBold: Capabilities.Weight := Same(kBoldWeightValue);
      Kw.kInvalid:
        begin
          if not Numbers(Value, 1, 1000, Range) then Exit;
          Capabilities.Weight := Range;
        end;
    end;
  Result := True;
end;

class function TFontFace.FromRule(Rule: TStyleRuleFontFace; LayerOrder: Word; Loader: TFontLoader;
  Resolver: TCSSLengthResolver): TFontFace;
var
  Properties: TCSSPropertyValueSet;
  Family, Source, Value: TCSSValue;
  Face: TFontFace;
  Ranges: TArray<TUnicodeRange>;
  Normal: TFontSelectionCapabilities;
  Item: TCSSFontFaceSrcValue;
  I: SizeInt;

  function Part(ID: TCSSPropertyID): TOptional<Single>;
  var Value: TCSSValue;
  begin
    Result := TOptional<Single>.None;
    Value := Properties.GetPropertyCSSValue(ID);
    if Value is TCSSPrimitiveValue then
      Result := Single(TCSSPrimitiveValue(Value).ComputeValueInCanonicalUnit(Resolver) / 100);
  end;

begin
  Properties := Rule.Properties;
  Family := Properties.GetPropertyCSSValue(P.kFontFamily);
  Source := Properties.GetPropertyCSSValue(P.kSrc);
  if not (Family is TCSSFontFamilyValue) or not (Source is TCSSValueList) then Exit(nil);
  Face := TFontFace.Create;
  Face.FFamily := TCSSFontFamilyValue(Family).Value;
  Face.FLayerOrder := LayerOrder;
  { without a word in the rule, or with auto, a variable font may say what it can }
  Normal := TFontSelectionCapabilities.Create(TFontSelectionRange.Create(kNormalWidthValue, kNormalWidthValue),
    TFontSelectionRange.Create(kNormalSlopeValue, kNormalSlopeValue),
    TFontSelectionRange.Create(kNormalWeightValue, kNormalWeightValue));
  Face.FCapabilities := Normal;
  if not ReadCapabilities(Properties, Resolver, Face.FCapabilities) then Face.FCapabilities := Normal;
  if not Face.FCapabilities.IsValid then Exit(nil);
  Ranges := nil;
  Value := Properties.GetPropertyCSSValue(P.kUnicodeRange);
  if Value is TCSSValueList then
  begin
    SetLength(Ranges, TCSSValueList(Value).Count);
    for I := 0 to High(Ranges) do
      with TCSSUnicodeRangeValue(TCSSValueList(Value)[I]) do Ranges[I] := TUnicodeRange.Create(From, To_);
  end;
  Face.FRanges := TUnicodeRangeSet.Create(Ranges);
  Face.FFeatures := ConvertFontFeatureSettings(Properties.GetPropertyCSSValue(P.kFontFeatureSettings), Resolver);
  Face.FVariations := ConvertFontVariationSettings(Properties.GetPropertyCSSValue(P.kFontVariationSettings),
    Resolver);
  case WordOf(Properties.GetPropertyCSSValue(P.kFontDisplay)) of
    Kw.kBlock: Face.FDisplay := kDisplayBlock;
    Kw.kSwap: Face.FDisplay := kDisplaySwap;
    Kw.kFallback: Face.FDisplay := kDisplayFallback;
    Kw.kOptional: Face.FDisplay := kDisplayOptional;
  end;
  Face.FMetrics.Ascent := Part(P.kAscentOverride);
  Face.FMetrics.Descent := Part(P.kDescentOverride);
  Face.FMetrics.LineGap := Part(P.kLineGapOverride);
  Face.FSizeAdjust := Part(P.kSizeAdjust).ValueOr(1);
  for I := 0 to TCSSValueList(Source).Count - 1 do
  begin
    Item := TCSSFontFaceSrcValue(TCSSValueList(Source)[I]);
    if Item.IsLocal then
      Insert(TLocalFontFaceSource.Create(Item.LocalName), Face.FSources, Length(Face.FSources))
    else if Item.IsSupportedFormat then
      Insert(TRemoteFontFaceSource.Create(Face, Loader, TGURL.Create(SV(Item.Uri.UrlData.ResolvedUrl.Text))),
        Face.FSources, Length(Face.FSources));
  end;
  Result := Face;
end;

procedure TFontFace.Trace(Visitor: TVisitor);
var Source: TCSSFontFaceSource; Segmented: TCSSSegmentedFontFace;
begin
  Visitor.Trace(FRanges);
  for Source in FSources do Visitor.Trace(Source);
  for Segmented in FSegmented do Visitor.Trace(Segmented);
  inherited;
end;

function TFontFace.IsValid: Boolean;
begin
  Result := FSources <> nil;
end;

procedure TFontFace.DropSource;
begin
  Delete(FSources, 0, 1);
end;

{ or it is not to be had }
procedure TFontFace.FontLoaded(Source: TCSSFontFaceSource);
var Segmented: TCSSSegmentedFontFace;
begin
  if not IsValid or (Source <> FSources[0]) then Exit;
  if FStatus = kLoading then
    if Source.IsValid then FStatus := kLoaded
    else
    begin
      DropSource;
      Load;
    end;
  for Segmented in FSegmented do Segmented.FontFaceInvalidated;
end;

function TFontFace.GetFontData(const Description: TFontDescription): TSimpleFontData;
var Changed: TFontDescription; Size: Single;
begin
  if FSizeAdjust <> 1 then Changed := Description.SizeAdjustedFontDescription(FSizeAdjust)
  else Changed := Description;
  Changed.MergeFontFeatureSettingsWithDescriptor(FFeatures);
  Changed.MergeFontVariationSettingsWithDescriptor(FVariations);
  while FSources <> nil do
  begin
    Result := FSources[0].GetFontData(Changed, FCapabilities);
    if Result = nil then
    begin
      DropSource;
      Continue;
    end;
    if Changed.HasSizeAdjust and MetricsMultiplierAdjustedFontSize(Result, Changed, Size) then
    begin
      Changed.AdjustedSize := Size;
      Result := FSources[0].GetFontData(Changed, FCapabilities);
    end;
    if not (FMetrics = TFontMetricsOverride.None) then Result := Result.MetricsOverriddenFontData(FMetrics);
    if (FStatus = kUnloaded) and (FSources[0].IsLoading or FSources[0].IsLoaded) then FStatus := kLoading;
    if (FStatus = kLoading) and FSources[0].IsLoaded then FStatus := kLoaded;
    Exit;
  end;
  Result := nil;
  FStatus := kError;
end;

function TFontFace.MaybeLoadFont(const Text: UnicodeString): Boolean;
begin
  Result := (Text <> '') and FRanges.Contains(CodePointAt(SV(Text), 0));
  if Result and (FStatus = kUnloaded) then Load;
end;

function TFontFace.MaybeLoadFont(Range: TFontDataForRangeSet): Boolean;
begin
  Result := FRanges = Range.Ranges;
  if Result and (FStatus = kUnloaded) then Load;
end;

procedure TFontFace.Load;
begin
  FStatus := kLoading;
  while FSources <> nil do
  begin
    if FSources[0].IsValid then
    begin
      if FSources[0].IsLoaded then FStatus := kLoaded else FSources[0].BeginLoadIfNeeded;
      Exit;
    end;
    DropSource;
  end;
  FStatus := kError;
end;

{ --- TCSSSegmentedFontFace --- }

constructor TCSSSegmentedFontFace.Create(const Capabilities: TFontSelectionCapabilities);
begin
  FCapabilities := Capabilities;
end;

procedure TCSSSegmentedFontFace.Trace(Visitor: TVisitor);
var Face: TFontFace; Entry: THashMap<RawByteString, TSegmentedFontData>.PEntry;
begin
  for Face in FFaces do Visitor.Trace(Face);
  for Entry in FFontData do Visitor.Trace(Entry.Value);
  inherited;
end;

function TCSSSegmentedFontFace.IsValid: Boolean;
var Face: TFontFace;
begin
  for Face in FFaces do
    if Face.IsValid then Exit(True);
  Result := False;
end;

procedure TCSSSegmentedFontFace.FontFaceInvalidated;
begin
  FFontData.Clear;
end;

procedure TCSSSegmentedFontFace.AddFontFace(Face: TFontFace);
var Place: LongInt;
begin
  FFontData.Clear;
  Insert(Self, Face.FSegmented, Length(Face.FSegmented));
  Place := Length(FFaces);
  while (Place > 0) and (FFaces[Place - 1].LayerOrder > Face.LayerOrder) do Dec(Place);
  Insert(Face, FFaces, Place);
end;

function TCSSSegmentedFontFace.GetFontData(const Description: TFontDescription): TFontData;
var
  Key: RawByteString;
  Entry: THashMap<RawByteString, TSegmentedFontData>.PEntry;
  Changed: TFontDescription;
  Found: TSegmentedFontData;
  Font: TSimpleFontData;
  I: LongInt;
begin
  if not IsValid then Exit(nil);
  Key := FontCacheKey(Description);
  Entry := FFontData.Find(Key);
  if Entry <> nil then Exit(Entry.Value);
  Changed := Description;
  Changed.SyntheticBold := (FCapabilities.Weight.Maximum < kBoldThreshold) and
    (Description.Weight >= kBoldThreshold) and Description.SyntheticBoldAllowed;
  Changed.SyntheticItalic := (FCapabilities.Slope.Maximum < kItalicSlopeValue) and
    (Description.Style >= kItalicSlopeValue) and Description.SyntheticItalicAllowed;
  Found := TSegmentedFontData.Create;
  for I := High(FFaces) downto 0 do
  begin
    if not FFaces[I].IsValid then Continue;
    Font := FFaces[I].GetFontData(Changed);
    if Font <> nil then Found.AppendFace(TFontDataForRangeSet.Create(Font, FFaces[I].Ranges));
  end;
  if Found.FaceCount = 0 then Exit(nil);
  FFontData.Insert(Key, Found);
  Result := Found;
end;

procedure TCSSSegmentedFontFace.WillUseFontData(const Text: UnicodeString);
var I: LongInt;
begin
  for I := High(FFaces) downto 0 do
    if (FFaces[I].Status <> kUnloaded) or FFaces[I].MaybeLoadFont(Text) then Exit;
end;

procedure TCSSSegmentedFontFace.WillUseRange(Range: TFontDataForRangeSet);
var I: LongInt;
begin
  for I := High(FFaces) downto 0 do
    if FFaces[I].MaybeLoadFont(Range) then Exit;
end;

end.
