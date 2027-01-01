{ blink.css_font_face - the fonts of @font-face: what the rule says, where the
  font is and whether it is there yet, and those of one family that differ only
  in their characters. After Chromium 150's third_party/blink/renderer/core/
  css/font_face.*, css_font_face.*, css_font_face_source.*,
  local_font_face_source.*, remote_font_face_source.*, css_custom_font_data.h
  and css_segmented_font_face.*. Copyright (C) 2007, 2008, 2011 Apple Inc.,
  2013 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/blink-apple.txt and LICENSE.

  What is different here:
  - FontFace and CSSFontFace are one. What scripts do with it is in blink.font_face.
  - Fonts that are needed wait in a list until the program has time to load
    them. So nothing changes while text is shaped.
  - There is no clock: a font is waited for however long it takes.
  - Two rules with the same address share the font. }
unit blink.css_font_face;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  SysUtils, url.gurl, blink.heap, blink.hash_map, blink.atomic_string, blink.css_value, blink.css_length_resolver,
  blink.css_property_value_set, blink.style_rule, blink.unicode_range_set, blink.font_description,
  blink.font_selection_types, blink.simple_font_data, blink.font_custom_platform_data, blink.font, blink.idl,
  blink.script_wrappable;

type
  { What document.fonts tells a script about a face. }
  TFontFaceStatus = (kUnloaded, kLoading, kLoaded, kError);

  { how text looks while the font is loading: it is not there, or in another font }
  TFontDisplay = (kDisplayAuto, kDisplayBlock, kDisplaySwap, kDisplayFallback, kDisplayOptional);

  { False if it cannot be had }
  TLoadFont = function(const Url: TGURL; out Data: TBytes): Boolean of object;
  { Begins to fetch a font over the network. True if it will come later, and False if it has to be read at once with
    TLoadFont. }
  TFontComesLater = function(const Url: TGURL): Boolean of object;

  TFontFace = class;
  TCSSSegmentedFontFace = class;

  { one of src }
  TCSSFontFaceSource = class(TGarbageCollected)
  private
    { One font for each size and setting that was asked for, under the key of the font cache. }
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
    { It has come or failed, and it was asked for but has not come yet. }
    FIsFinished, FIsWaiting: Boolean;
    { Data is nil if the font could not be had. }
    procedure Finish(Data: TFontCustomPlatformData);
  protected
    function CreateFontData(const Description: TFontDescription;
      const Capabilities: TFontSelectionCapabilities): TSimpleFontData; override;
  public
    constructor Create(Face: TFontFace; Loader: TFontLoader; const Url: TGURL);
    { it is there already }
    constructor CreateWith(Face: TFontFace; Data: TFontCustomPlatformData);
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
    { those that are on their way }
    FComing: TArray<TRemoteFontFaceSource>;
    FOnComesLater: TFontComesLater;
    { by address. nil: it cannot be had }
    FKnown: THashMap<RawByteString, TFontCustomPlatformData>;
    FSelector: TFontSelector;
    FOnLoadFont: TLoadFont;
    function GetHasWaiting: Boolean;
  public
    { the window that they are for, or nil }
    Owner: TGarbageCollected;
    procedure Trace(Visitor: TVisitor); override;
    { Afterwards text must be shaped again. Not while text is being shaped }
    procedure LoadWaiting;
    { one of those on their way has come }
    procedure Arrived;
    { True if it is on its way and must not be waited for }
    property OnComesLater: TFontComesLater read FOnComesLater write FOnComesLater;
    property HasWaiting: Boolean read GetHasWaiting;
    { is told of the new fonts }
    property Selector: TFontSelector read FSelector write FSelector;
    property OnLoadFont: TLoadFont read FOnLoadFont write FOnLoadFont;
  end;

  { one @font-face }
  TFontFace = class(TScriptWrappable)
  private
    FProperties: TCSSPropertyValueSet;
    FOwnsProperties: Boolean;
    FLoader: TFontLoader;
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
    { The groups it stands in. They have to know when the font arrives. }
    FSegmented: TArray<TCSSSegmentedFontFace>;
    { Goes on to the next address of src. }
    procedure DropSource;
    { One of the sources has come, or cannot be had. }
    procedure FontLoaded(Source: TCSSFontFaceSource);
    procedure SetStatus(Value: TFontFaceStatus);
  public
    { of blink.font_face: what scripts wait for }
    Script: TGarbageCollected;
    { the rule in a style sheet that it is from }
    Rule: TStyleRuleFontFace;
    { what stood in it }
    RuleText: UnicodeString;
    { Properties, if there are any, belong to it from now on }
    constructor Create(Loader: TFontLoader; Properties: TCSSPropertyValueSet);
    function IdlInterface: LongInt; override;
    { what Properties say, but for the sources. False if the rule is of no use }
    function ReadDescriptors(Resolver: TCSSLengthResolver): Boolean;
    { those of src }
    procedure AddSources;
    { the letters are these bytes. False if they are no font }
    function AddData(const Data: TBytes): Boolean;
    { it is of no use: what was said of it was wrong }
    procedure Break_;
    { those of a rule stay as they are when a script changes the face }
    procedure OwnProperties;
    { no family has it any more }
    procedure Forget;
    procedure Load;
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
    property Properties: TCSSPropertyValueSet read FProperties;
    property Loader: TFontLoader read FLoader;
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
    { The fonts of all faces together, for each size and setting that was asked for. }
    FFontData: THashMap<RawByteString, TSegmentedFontData>;
    { A face has another font now. }
    procedure FontFaceInvalidated;
  public
    constructor Create(const Capabilities: TFontSelectionCapabilities);
    procedure Trace(Visitor: TVisitor); override;
    function IsValid: Boolean;
    procedure AddFontFace(Face: TFontFace);
    function GetFontData(const Description: TFontDescription): TFontData;
    { Text will be shown soon: begins to load what it needs. }
    procedure WillUseFontData(const Text: UnicodeString);
    { The same for a letter that was found in this range while text was shaped. }
    procedure WillUseRange(Range: TFontDataForRangeSet);
    { those that have a letter of Text }
    procedure Match(const Text: UnicodeString; var Faces: TArray<TFontFace>);
    { False if it is known that a font for the letter is still to be loaded }
    function CheckFont(CodePoint: LongWord): Boolean;
    property Capabilities: TFontSelectionCapabilities read FCapabilities;
  end;

var
  { of a face, as it changes. nil if nobody wants to know }
  FontFaceStatusChanged: procedure(Face: TFontFace) = nil;

implementation

uses
  Math, base.strings.string_view, blink.network_utils, blink.string_view, blink.string_functions, blink.optional,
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

{ IsVisible says whether text is shown in another font until the right one has come. }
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

{ The shaper calls this for the first letter that needs the font. It only puts the font on a list. }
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

{ Any font with this data stands in for another one. }
function TCSSCustomFontData.IsLoadingFallback: Boolean;
begin
  Result := True;
end;

{ Text takes up its room but is not painted, so that nothing jumps too much when the font comes. }
function TCSSCustomFontData.ShouldSkipDrawing: Boolean;
begin
  Result := not FIsVisible and FIsLoading;
end;

{ A font inside the address itself is there so soon that it is not worth to paint without it. }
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

{ These answers are right for a font of the computer, which never has to be waited for. A font from the network has
  others. }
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

{ Nothing to do for a font that is there. }
procedure TCSSFontFaceSource.BeginLoadIfNeeded;
begin
end;

{ Each size is made only once. }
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

{ Asked anew each time, as finding a font by its full name is quick. }
function TLocalFontFaceSource.IsValid: Boolean;
begin
  Result := (FontCache.FontManager <> nil) and (FontCache.FontManager.MatchUniqueName(FName) <> nil);
end;

function TLocalFontFaceSource.IsLocal: Boolean;
begin
  Result := True;
end;

{ IsValid has just said that there is such a font. }
function TLocalFontFaceSource.CreateFontData(const Description: TFontDescription;
  const Capabilities: TFontSelectionCapabilities): TSimpleFontData;
begin
  Result := TSimpleFontData.Create(TFontCustomPlatformData.Create(FontCache.FontManager.MatchUniqueName(FName)).
    GetFontPlatformData(Description, Capabilities));
end;

{ --- TRemoteFontFaceSource --- }

{ Another rule may have had the same address. Then the font is there already, or it is known that it cannot be had. }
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

{ For FontFace objects that a script has made from bytes. }
constructor TRemoteFontFaceSource.CreateWith(Face: TFontFace; Data: TFontCustomPlatformData);
begin
  FFace := Face;
  FIsFinished := True;
  FData := Data;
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

{ As long as it is on its way there is hope. }
function TRemoteFontFaceSource.IsValid: Boolean;
begin
  Result := not FIsFinished or (FData <> nil);
end;

{ The bytes stand in the address itself. }
function TRemoteFontFaceSource.IsPendingDataUrl: Boolean;
begin
  Result := not FIsFinished and FUrl.SchemeIs('data');
end;

{ Nothing is loaded here, as this may happen in the middle of shaping. The font waits for LoadWaiting. }
procedure TRemoteFontFaceSource.BeginLoadIfNeeded;
begin
  if FIsFinished or FIsWaiting then Exit;
  FIsWaiting := True;
  Insert(Self, FLoader.FWaiting, Length(FLoader.FWaiting));
  if FFace.FStatus = kUnloaded then FFace.SetStatus(kLoading);
end;

{ The face hears of it at the end, when all here is in order. }
procedure TRemoteFontFaceSource.Finish(Data: TFontCustomPlatformData);
begin
  FIsWaiting := False;
  FIsFinished := True;
  FData := Data;
  { these were made of the font that stood in }
  FFontData.Clear;
  FFace.FontLoaded(Self);
end;

{ Before the font is there, one of the computer stands in for it. It carries a note that says what it stands for, so
  that shaping begins the download. }
function TRemoteFontFaceSource.CreateFontData(const Description: TFontDescription;
  const Capabilities: TFontSelectionCapabilities): TSimpleFontData;
var StandIn: TSimpleFontData;
begin
  if FIsFinished then
    Exit(TSimpleFontData.Create(FData.GetFontPlatformData(Description, Capabilities), TCustomFontData.Create));
  StandIn := FontCache.GetLastResortFallbackFont(Description);
  if StandIn = nil then Exit(nil);
  Result := TSimpleFontData.Create(StandIn.PlatformData, TCSSCustomFontData.Create(Self,
    { with the other settings text stays invisible until the font has come }
    FFace.Display in [kDisplaySwap, kDisplayOptional]));
end;

{ --- TFontLoader --- }

procedure TFontLoader.Trace(Visitor: TVisitor);
var Source: TRemoteFontFaceSource; Entry: THashMap<RawByteString, TFontCustomPlatformData>.PEntry;
begin
  for Source in FWaiting do Visitor.Trace(Source);
  for Source in FComing do Visitor.Trace(Source);
  for Entry in FKnown do Visitor.Trace(Entry.Value);
  Visitor.Trace(FSelector);
  Visitor.Trace(Owner);
  inherited;
end;

function TFontLoader.GetHasWaiting: Boolean;
begin
  Result := FWaiting <> nil;
end;

{ Goes through all fonts that text has asked for since the last time. While one is finished, others may be added: a rule
  goes on to its next address if the first one fails. So it goes on until none is left. }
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
      else if Source.FUrl.SchemeIsHTTPOrHTTPS and Assigned(FOnComesLater) and FOnComesLater(Source.FUrl) then
      begin
        { until then another font stands in for it }
        Insert(Source, FComing, Length(FComing));
        Continue;
      end
      else
      begin
        { not known yet and not to be fetched in the background: read now }
        Data := nil;
        if Source.FUrl.SchemeIs('data') then IsThere := ReadDataUrl(Source.FUrl, Data)
        else IsThere := Source.FUrl.IsValid and Assigned(FOnLoadFont) and FOnLoadFont(Source.FUrl, Data);
        if IsThere then Font := TFontCustomPlatformData.FromBytes(Data) else Font := nil;
        FKnown.Insert(Key, Font);
      end;
      Source.Finish(Font);
    end;
  end;
  { all text that uses such a font has to be laid out again }
  if FSelector <> nil then FSelector.FallbackMap.FontsNeedUpdate(kFontFaceLoaded);
end;

{ The others that are not there yet go back to where they were: LoadWaiting asks for each of them again, and finds those
  that have come. }
procedure TFontLoader.Arrived;
begin
  FWaiting := Concat(FWaiting, FComing);
  FComing := nil;
  LoadWaiting;
end;

{ --- TFontFace --- }

{ kInvalid for everything that is not a word, such as a number. }
function WordOf(Value: TCSSValue): TCSSValueID; inline;
begin
  if Value is TCSSIdentifierValue then Result := TCSSIdentifierValue(Value).ValueID else Result := Kw.kInvalid;
end;

{ What the rule says about width, slope and weight. False if one of them says nothing that makes sense: then none of
  them counts. }
function ReadCapabilities(Properties: TCSSPropertyValueSet; Resolver: TCSSLengthResolver;
  var Capabilities: TFontSelectionCapabilities): Boolean;

  { a range that has only one value }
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
    { a variable font has all values between the two }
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
          { the word oblique stands first, and one or two angles behind it }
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

{ Scripts and rules both come here. What the face is good for is only known after ReadDescriptors. }
constructor TFontFace.Create(Loader: TFontLoader; Properties: TCSSPropertyValueSet);
begin
  inherited Create;
  FLoader := Loader;
  FProperties := Properties;
  FSizeAdjust := 1;
end;

{ How the bindings know what to wrap it as. }
function TFontFace.IdlInterface: LongInt;
begin
  Result := iFontFace;
end;

{ A rule without a name or without an address cannot be used, so there is no face for it. }
class function TFontFace.FromRule(Rule: TStyleRuleFontFace; LayerOrder: Word; Loader: TFontLoader;
  Resolver: TCSSLengthResolver): TFontFace;
var
  Properties: TCSSPropertyValueSet;
begin
  Properties := Rule.Properties;
  if not (Properties.GetPropertyCSSValue(P.kFontFamily) is TCSSFontFamilyValue) or
    not (Properties.GetPropertyCSSValue(P.kSrc) is TCSSValueList) then Exit(nil);
  Result := TFontFace.Create(Loader, Properties);
  Result.Rule := Rule;
  Result.FLayerOrder := LayerOrder;
  if not Result.ReadDescriptors(Resolver) then Exit(nil);
  Result.AddSources;
end;

{ Called again when a script changes one of them. What is wrong or missing gets the usual value, but the rule as a whole
  only fails if its ranges cannot be. }
function TFontFace.ReadDescriptors(Resolver: TCSSLengthResolver): Boolean;
var
  Value: TCSSValue;
  Ranges: TArray<TUnicodeRange>;
  Normal: TFontSelectionCapabilities;
  I: SizeInt;

  { a percentage as a part of 1, or nothing }
  function Part(ID: TCSSPropertyID): TOptional<Single>;
  var Value: TCSSValue;
  begin
    Result := TOptional<Single>.None;
    Value := FProperties.GetPropertyCSSValue(ID);
    if Value is TCSSPrimitiveValue then
      Result := Single(TCSSPrimitiveValue(Value).ComputeValueInCanonicalUnit(Resolver) / 100);
  end;

begin
  Value := FProperties.GetPropertyCSSValue(P.kFontFamily);
  if Value is TCSSFontFamilyValue then FFamily := TCSSFontFamilyValue(Value).Value;
  { without a word in the rule, or with auto, a variable font may say what it can }
  Normal := TFontSelectionCapabilities.Create(TFontSelectionRange.Create(kNormalWidthValue, kNormalWidthValue),
    TFontSelectionRange.Create(kNormalSlopeValue, kNormalSlopeValue),
    TFontSelectionRange.Create(kNormalWeightValue, kNormalWeightValue));
  FCapabilities := Normal;
  if not ReadCapabilities(FProperties, Resolver, FCapabilities) then FCapabilities := Normal;
  if not FCapabilities.IsValid then Exit(False);
  { without unicode-range the face is for all characters }
  Ranges := nil;
  Value := FProperties.GetPropertyCSSValue(P.kUnicodeRange);
  if Value is TCSSValueList then
  begin
    SetLength(Ranges, TCSSValueList(Value).Count);
    for I := 0 to High(Ranges) do
      with TCSSUnicodeRangeValue(TCSSValueList(Value)[I]) do Ranges[I] := TUnicodeRange.Create(From, To_);
  end;
  FRanges := TUnicodeRangeSet.Create(Ranges);
  FFeatures := ConvertFontFeatureSettings(FProperties.GetPropertyCSSValue(P.kFontFeatureSettings), Resolver);
  FVariations := ConvertFontVariationSettings(FProperties.GetPropertyCSSValue(P.kFontVariationSettings), Resolver);
  FDisplay := kDisplayAuto;
  case WordOf(FProperties.GetPropertyCSSValue(P.kFontDisplay)) of
    Kw.kBlock: FDisplay := kDisplayBlock;
    Kw.kSwap: FDisplay := kDisplaySwap;
    Kw.kFallback: FDisplay := kDisplayFallback;
    Kw.kOptional: FDisplay := kDisplayOptional;
  end;
  { how tall lines are, as the page wants it and not as the font has it }
  FMetrics.Ascent := Part(P.kAscentOverride);
  FMetrics.Descent := Part(P.kDescentOverride);
  FMetrics.LineGap := Part(P.kLineGapOverride);
  FSizeAdjust := Part(P.kSizeAdjust).ValueOr(1);
  Result := True;
end;

{ They stay in the order of the rule: the first one that can be had is taken. An address with a format that is not known
  here is left out, so that nobody downloads it for nothing. }
procedure TFontFace.AddSources;
var
  List: TCSSValueList;
  Item: TCSSFontFaceSrcValue;
  I: SizeInt;
begin
  List := TCSSValueList(FProperties.GetPropertyCSSValue(P.kSrc));
  for I := 0 to List.Count - 1 do
  begin
    Item := TCSSFontFaceSrcValue(List[I]);
    if Item.IsLocal then
      Insert(TLocalFontFaceSource.Create(Item.LocalName), FSources, Length(FSources))
    else if Item.IsSupportedFormat then
      Insert(TRemoteFontFaceSource.Create(Self, FLoader, TGURL.Create(SV(Item.Uri.UrlData.ResolvedUrl.Text))),
        FSources, Length(FSources));
  end;
end;

{ Bytes from a script need no download, so the face is done at once. }
function TFontFace.AddData(const Data: TBytes): Boolean;
var Font: TFontCustomPlatformData;
begin
  Font := TFontCustomPlatformData.FromBytes(Data);
  Result := Font <> nil;
  if Result then
  begin
    Insert(TRemoteFontFaceSource.CreateWith(Self, Font), FSources, Length(FSources));
    SetStatus(kLoaded);
  end
  else SetStatus(kError);
end;

{ Without a source nothing can be shown with it. }
procedure TFontFace.Break_;
begin
  FSources := nil;
  SetStatus(kError);
end;

{ The face of a rule shares its properties with the rule until a script writes to it. }
procedure TFontFace.OwnProperties;
begin
  if (Rule <> nil) and not FOwnsProperties then FProperties := FProperties.Copy_;
  FOwnsProperties := True;
end;

{ Afterwards a font that arrives for it does not make any text new. }
procedure TFontFace.Forget;
begin
  FSegmented := nil;
end;

{ Only a change is worth telling. }
procedure TFontFace.SetStatus(Value: TFontFaceStatus);
begin
  if FStatus = Value then Exit;
  FStatus := Value;
  if Assigned(FontFaceStatusChanged) then FontFaceStatusChanged(Self);
end;

procedure TFontFace.Trace(Visitor: TVisitor);
var Source: TCSSFontFaceSource; Segmented: TCSSSegmentedFontFace;
begin
  Visitor.Trace(FRanges);
  Visitor.Trace(FProperties);
  Visitor.Trace(FLoader);
  Visitor.Trace(Script);
  Visitor.Trace(Rule);
  for Source in FSources do Visitor.Trace(Source);
  for Segmented in FSegmented do Visitor.Trace(Segmented);
  inherited;
end;

{ DropSource takes away each source that has failed. }
function TFontFace.IsValid: Boolean;
begin
  Result := FSources <> nil;
end;

procedure TFontFace.DropSource;
begin
  Delete(FSources, 0, 1);
end;

{ Also called if the source is not to be had. Then the next one gets its turn. }
procedure TFontFace.FontLoaded(Source: TCSSFontFaceSource);
var Segmented: TCSSSegmentedFontFace;
begin
  { somebody has already gone on to another source }
  if not IsValid or (Source <> FSources[0]) then Exit;
  if FStatus = kLoading then
    if Source.IsValid then SetStatus(kLoaded)
    else
    begin
      DropSource;
      Load;
    end;
  for Segmented in FSegmented do Segmented.FontFaceInvalidated;
end;

{ The font in the size that Description asks for, with everything the rule adds to it. nil if no source is left. }
function TFontFace.GetFontData(const Description: TFontDescription): TSimpleFontData;
var Changed: TFontDescription; Size: Single;
begin
  { size-adjust makes one font as large to the eye as another one }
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
    { font-size-adjust depends on how tall the small letters are, and this is only known with the font at hand }
    if Changed.HasSizeAdjust and MetricsMultiplierAdjustedFontSize(Result, Changed, Size) then
    begin
      Changed.AdjustedSize := Size;
      Result := FSources[0].GetFontData(Changed, FCapabilities);
    end;
    if not (FMetrics = TFontMetricsOverride.None) then Result := Result.MetricsOverriddenFontData(FMetrics);
    { a font of the computer goes through both states at once, because scripts expect to see both }
    if (FStatus = kUnloaded) and (FSources[0].IsLoading or FSources[0].IsLoaded) then SetStatus(kLoading);
    if (FStatus = kLoading) and FSources[0].IsLoaded then SetStatus(kLoaded);
    Exit;
  end;
  Result := nil;
  SetStatus(kError);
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

{ Takes the first source that is any good. It may be there already, and otherwise it is put on the list. }
procedure TFontFace.Load;
begin
  SetStatus(kLoading);
  while FSources <> nil do
  begin
    if FSources[0].IsValid then
    begin
      if FSources[0].IsLoaded then SetStatus(kLoaded) else FSources[0].BeginLoadIfNeeded;
      Exit;
    end;
    DropSource;
  end;
  SetStatus(kError);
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

{ One good face is enough. }
function TCSSSegmentedFontFace.IsValid: Boolean;
var Face: TFontFace;
begin
  for Face in FFaces do
    if Face.IsValid then Exit(True);
  Result := False;
end;

{ The fonts are put together anew at the next call of GetFontData. }
procedure TCSSSegmentedFontFace.FontFaceInvalidated;
begin
  FFontData.Clear;
end;

{ Later faces win, but those of a higher layer win over all of a lower one. So the new one goes behind the last one of
  its own layer. }
procedure TCSSSegmentedFontFace.AddFontFace(Face: TFontFace);
var Place: LongInt;
begin
  FFontData.Clear;
  Insert(Self, Face.FSegmented, Length(Face.FSegmented));
  Place := Length(FFaces);
  while (Place > 0) and (FFaces[Place - 1].LayerOrder > Face.LayerOrder) do Dec(Place);
  Insert(Face, FFaces, Place);
end;

{ One font made of several, each with the characters it is for. The last face stands first in it, as it is asked first.
  }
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
  { if no face is bold enough or slanted, the letters are made so when they are drawn }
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

{ Ends at the first face that is for the text, or that is loading already. }
procedure TCSSSegmentedFontFace.WillUseFontData(const Text: UnicodeString);
var I: LongInt;
begin
  for I := High(FFaces) downto 0 do
    if (FFaces[I].Status <> kUnloaded) or FFaces[I].MaybeLoadFont(Text) then Exit;
end;

{ For document.fonts.load and check. A face is listed once, however many letters it has. }
procedure TCSSSegmentedFontFace.Match(const Text: UnicodeString; var Faces: TArray<TFontFace>);
var Face: TFontFace; I: SizeInt;
begin
  if (Text = '') or not IsValid then Exit;
  for Face in FFaces do
  begin
    I := 1;
    while I <= Length(Text) do
      if Face.Ranges.Contains(NextCodePoint(Text, I)) then
      begin
        Insert(Face, Faces, Length(Faces));
        Break;
      end;
  end;
end;

{ A letter that no face has will not make anything load, so that is True too. }
function TCSSSegmentedFontFace.CheckFont(CodePoint: LongWord): Boolean;
var I: LongInt;
begin
  { the last one that has it is in use }
  for I := High(FFaces) downto 0 do
    if (FFaces[I].Status <> kError) and FFaces[I].Ranges.Contains(CodePoint) then
      Exit(FFaces[I].Status = kLoaded);
  Result := True;
end;

{ Only the face that the range is of begins to load. }
procedure TCSSSegmentedFontFace.WillUseRange(Range: TFontDataForRangeSet);
var I: LongInt;
begin
  for I := High(FFaces) downto 0 do
    if FFaces[I].MaybeLoadFont(Range) then Exit;
end;

end.
