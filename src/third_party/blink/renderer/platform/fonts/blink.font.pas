{ blink.font - all that a style says about its font, and the fonts that come of
  it: one after the other for each character. After Chromium 150's third_party/
  blink/renderer/platform/fonts/: font.cc, font_fallback_list.cc, font_fallback_
  map.cc, font_fallback_iterator.cc, font_selector.cc, segmented_font_data.cc,
  font_data_for_range_set.cc, and platform/text/tab_size.h. Copyright (C) 1999,
  2000 Lars Knoll, 1999, 2001 Antti Koivisto, 2000 Dirk Mueller, 2003-2011 Apple
  Inc., 2008, 2010 Google Inc., 2015 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. GNU LGPL version 2 or later for what came
  from Lars Knoll and others, see licences/lgpl-2.txt; the rest BSD licence, see
  LICENSE.

  What is different here:
  - what draws text is in the unit that draws
  - fonts are not looked for in advance, when only their names are known
  - whether text can be shaped word by word is not asked: only the canvas does it }
unit blink.font;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.hash_map, blink.atomic_string, blink.layout_unit, blink.unicode_range_set,
  blink.font_description, blink.simple_font_data, blink.font_cache, blink.run_segmenter, harfbuzz.shaper;

type
  { characters that are still without a glyph, so that only fonts that have one
    of them are tried }
  THintCharList = TArray<LongInt>;

  { a font, and the characters for which it is to be used }
  TFontDataForRangeSet = class(TGarbageCollected)
  private
    FFontData: TSimpleFontData;
    FRanges: TUnicodeRangeSet;
  public
    { both may be nil }
    constructor Create(FontData: TSimpleFontData = nil; Ranges: TUnicodeRangeSet = nil);
    procedure Trace(Visitor: TVisitor); override;
    function Contains(C: LongInt): Boolean;
    function IsEntireRange: Boolean;
    function IsPendingCustomFont: Boolean;
    function IsPendingDataUrlCustomFont: Boolean;
    property FontData: TSimpleFontData read FFontData;
    property Ranges: TUnicodeRangeSet read FRanges;
  end;

  { several @font-face of one family }
  TSegmentedFontData = class(TFontData)
  private
    FFaces: TArray<TFontDataForRangeSet>;
    function GetFace(I: LongInt): TFontDataForRangeSet;
    function GetFaceCount: LongInt;
  public
    procedure Trace(Visitor: TVisitor); override;
    procedure AppendFace(Face: TFontDataForRangeSet);
    { the first is better than none }
    function FontDataForCharacter(C: LongInt): TSimpleFontData; override;
    function ContainsCharacter(C: LongInt): Boolean;
    function IsCustomFont: Boolean; override;
    function IsLoading: Boolean; override;
    function IsLoadingFallback: Boolean; override;
    function IsSegmented: Boolean; override;
    function ShouldSkipDrawing: Boolean; override;
    property FaceCount: LongInt read GetFaceCount;
    property FaceAt[I: LongInt]: TFontDataForRangeSet read GetFace;
  end;

  TFontSelector = class;

  { the fonts of one TFontDescription, found when they are needed }
  TFontFallbackList = class(TGarbageCollected)
  private
    FDescription: TFontDescription;
    FSelector: TFontSelector;
    FFonts: TArray<TFontData>;
    FPrimaryWithSpace, FPrimaryWithDigitZero, FPrimaryWithCjkWater, FPrimaryForTabSize: TSimpleFontData;
    { the next family to ask for, or -1 when all have been }
    FFamilyIndex: LongInt;
    FFeatures: THbFeatures;
    FHasLoadingFallback, FHasCustomFont, FIsInvalid, FHasFeatures, FHasNonInitialFeatures: Boolean;
    function GetFontData: TFontData;
    function DeterminePrimary(C: LongInt; ShouldContainGlyph: Boolean = False): TSimpleFontData;
    procedure ComputeFeatures;
  public
    { the last mark of text-emphasis that was shaped with it, for blink.text_emphasis }
    EmphasisMark: UnicodeString;
    EmphasisMarkShape: TGarbageCollected;
    constructor Create(const Description: TFontDescription; Selector: TFontSelector);
    procedure Trace(Visitor: TVisitor); override;
    function IsValid: Boolean; inline;
    procedure MarkInvalid; inline;
    { nil after the last }
    function FontDataAt(I: LongInt): TFontData;
    function PrimaryWithSpace: TSimpleFontData;
    function PrimaryWithDigitZero: TSimpleFontData;
    function PrimaryWithCjkWater: TSimpleFontData;
    function PrimaryForTabSize: TSimpleFontData;
    function Features: THbFeatures;
    { whether any was asked for that is not there without asking }
    function HasNonInitialFeatures: Boolean;
    function ShouldSkipDrawing: Boolean;
    property HasLoadingFallback: Boolean read FHasLoadingFallback;
    property HasCustomFont: Boolean read FHasCustomFont;
    property Selector: TFontSelector read FSelector;
    property Description: TFontDescription read FDescription;
  end;

  TFontInvalidationReason = (kFontFaceLoaded, kFontFaceDeleted, kGeneralInvalidation);

  { the lists that there are: styles that say the same share one }
  TFontFallbackMap = class(TFontCacheClient)
  private
    FSelector: TFontSelector;
    { by the hash of the description, or the next free number }
    FPlaces: THashMap<LongWord, LongInt>;
    FLists: TArray<TFontFallbackList>;
    FLimit: LongInt;
    procedure Put(List: TFontFallbackList);
  public
    constructor Create(Selector: TFontSelector);
    procedure Trace(Visitor: TVisitor); override;
    function Get(const Description: TFontDescription): TFontFallbackList;
    procedure InvalidateAll;
    procedure FontsNeedUpdate(Reason: TFontInvalidationReason);
    procedure FontCacheInvalidated; override;
  end;

  { knows what the names in a style mean: serif, and those from @font-face }
  TFontSelector = class(TFontCacheClient)
  private
    FMap: TFontFallbackMap;
    function GetMap: TFontFallbackMap;
  public
    Settings: TGenericFontFamilySettings;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    { nil: it doesn't know it; then a font of the computer may have that name }
    function GetFontData(const Description: TFontDescription; const Family: TFontFamily): TFontData; virtual;
    { text of this family is about to be shaped, or these characters of it: time to load it }
    procedure WillUseFontData(const Description: TFontDescription; const Family: TFontFamily;
      const Text: UnicodeString); virtual;
    procedure WillUseRange(const Description: TFontDescription; const Family: TAtomicString;
      Range: TFontDataForRangeSet); virtual;
    { empty if it is not one of the general ones }
    function FamilyNameFromSettings(const Description: TFontDescription; const Family: TFontFamily): TAtomicString;
    procedure FontCacheInvalidated; override;
    property FallbackMap: TFontFallbackMap read GetMap;
  end;

  { one font after the other for text that the ones before could not show }
  TFontFallbackIterator = record
  private type
    TStage = (kFallbackPriorityFonts, kFontGroupFonts, kSegmentedFace, kSystemFonts, kFirstCandidateForNotdefGlyph,
      kOutOfLuck);
  private
    FList: TFontFallbackList;
    FFontIndex, FFaceIndex: LongInt;
    FStage: TStage;
    FPriority: TFontFallbackPriority;
    { characters for which the system was asked, and typefaces that were given }
    FAsked, FReturned: TArray<LongInt>;
    FFirstCandidate: TFontDataForRangeSet;
    FLoading: TArray<TFontDataForRangeSet>;
    function UniqueOrNext(Candidate: TFontDataForRangeSet; const Hints: THintCharList): TFontDataForRangeSet;
    function RangeSetContributesForHint(const Hints: THintCharList; Face: TFontDataForRangeSet): Boolean;
    function UniqueSystemFontForHintList(const Hints: THintCharList): TSimpleFontData;
  public
    class function Create(List: TFontFallbackList; Priority: TFontFallbackPriority): TFontFallbackIterator; static;
    procedure Reset;
    function HasNext: Boolean; inline;
    { Next wants all characters that still have no font, and not just one of them }
    function NeedsHintList: Boolean;
    function Next(const Hints: THintCharList): TFontDataForRangeSet;
    class operator Equal(const A, B: TFontFallbackIterator): Boolean;
  end;

  TTabSize = record
    Value: Single;
    { Value is a number of spaces, not of pixels }
    IsSpaces: Boolean;
    class function Create(AValue: Single; AnIsSpaces: Boolean = True): TTabSize; static;
    function GetPixelSize(SpaceWidth: Single; LetterSpacing: Single = 0; WordSpacing: Single = 0): Single;
    class operator Equal(const A, B: TTabSize): Boolean;
  end;

  TFont = class(TGarbageCollected)
  private
    FDescription: TFontDescription;
    FSelector: TFontSelector;
    FList: TFontFallbackList;
    function GetDescription: PFontDescription; inline;
    function TabWidthInternal(FontData: TSimpleFontData; const TabSize: TTabSize; out Width: Single): Boolean;
  public
    { Selector may be nil }
    constructor Create(const Description: TFontDescription; Selector: TFontSelector = nil);
    procedure Trace(Visitor: TVisitor); override;
    function IsEqual(Other: TFont): Boolean;
    function FallbackList: TFontFallbackList;
    function CreateFallbackIterator(Priority: TFontFallbackPriority): TFontFallbackIterator;
    { the first font that has a space, a zero, or U+6C34 }
    function PrimaryFont: TSimpleFontData;
    function PrimaryFontWithDigitZero: TSimpleFontData;
    function PrimaryFontWithCjkWater: TSimpleFontData;
    function PrimaryFontForTabSize: TSimpleFontData;
    function SpaceWidth: Single;
    { of all tabs; and of one that begins at Position }
    function TabWidth(FontData: TSimpleFontData; const TabSize: TTabSize): Single; overload;
    function TabWidth(FontData: TSimpleFontData; const TabSize: TTabSize; Position: Single): Single; overload;
    function TabWidth(const TabSize: TTabSize; const Position: TLayoutUnit): TLayoutUnit; overload;
    function TextAutoSpaceInlineSize: Single;
    function Features: THbFeatures;
    function HasNonInitialFeatures: Boolean;
    procedure WillUseFontData(const Text: UnicodeString);
    { fonts were loaded since: text has to be shaped again }
    function IsFallbackValid: Boolean;
    { nothing of its text is shown while it is loading }
    function ShouldSkipDrawing: Boolean;
    function HasCustomFont: Boolean;
    property Description: PFontDescription read GetDescription;
    property Selector: TFontSelector read FSelector;
  end;

implementation

uses blink.string_functions, blink.math_functions, blink.character, icu.uscript;

const
  { the letter for water: a square one that every Chinese or Japanese font has }
  kCjkWaterCharacter = $6C34;

{ --- TFontDataForRangeSet --- }

constructor TFontDataForRangeSet.Create(FontData: TSimpleFontData; Ranges: TUnicodeRangeSet);
begin
  inherited Create;
  FFontData := FontData;
  FRanges := Ranges;
end;

procedure TFontDataForRangeSet.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FFontData);
  Visitor.Trace(FRanges);
  inherited;
end;

{ no ranges at all means that the font is for every character }
function TFontDataForRangeSet.Contains(C: LongInt): Boolean;
begin
  Result := (FRanges = nil) or FRanges.Contains(C);
end;

function TFontDataForRangeSet.IsEntireRange: Boolean;
begin
  Result := (FRanges = nil) or FRanges.IsEntireRange;
end;

function TFontDataForRangeSet.IsPendingCustomFont: Boolean;
begin
  Result := (FFontData <> nil) and FFontData.IsLoadingFallback;
end;

function TFontDataForRangeSet.IsPendingDataUrlCustomFont: Boolean;
begin
  Result := (FFontData <> nil) and FFontData.IsPendingDataUrlCustomFont;
end;

{ --- TSegmentedFontData --- }

procedure TSegmentedFontData.Trace(Visitor: TVisitor);
var Face: TFontDataForRangeSet;
begin
  for Face in FFaces do Visitor.Trace(Face);
  inherited;
end;

function TSegmentedFontData.GetFace(I: LongInt): TFontDataForRangeSet;
begin
  Result := FFaces[I];
end;

function TSegmentedFontData.GetFaceCount: LongInt;
begin
  Result := Length(FFaces);
end;

procedure TSegmentedFontData.AppendFace(Face: TFontDataForRangeSet);
begin
  Insert(Face, FFaces, Length(FFaces));
end;

{ the first face wins, as in the cascade; the first of all is better than
  nothing for the measures }
function TSegmentedFontData.FontDataForCharacter(C: LongInt): TSimpleFontData;
var Face: TFontDataForRangeSet;
begin
  for Face in FFaces do
    if Face.Contains(C) then Exit(Face.FontData);
  Result := FFaces[0].FontData;
end;

function TSegmentedFontData.ContainsCharacter(C: LongInt): Boolean;
var Face: TFontDataForRangeSet;
begin
  for Face in FFaces do
    if Face.Contains(C) then Exit(True);
  Result := False;
end;

function TSegmentedFontData.IsCustomFont: Boolean;
begin
  Result := True;
end;

{ one that is still loading is enough for the whole family to be loading }
function TSegmentedFontData.IsLoading: Boolean;
var Face: TFontDataForRangeSet;
begin
  for Face in FFaces do
    if Face.FontData.IsLoading then Exit(True);
  Result := False;
end;

function TSegmentedFontData.IsLoadingFallback: Boolean;
var Face: TFontDataForRangeSet;
begin
  for Face in FFaces do
    if Face.FontData.IsLoadingFallback then Exit(True);
  Result := False;
end;

function TSegmentedFontData.IsSegmented: Boolean;
begin
  Result := True;
end;

{ text must not be shown half, so one hidden face hides it all }
function TSegmentedFontData.ShouldSkipDrawing: Boolean;
var Face: TFontDataForRangeSet;
begin
  for Face in FFaces do
    if Face.FontData.ShouldSkipDrawing then Exit(True);
  Result := False;
end;

{ --- TFontFallbackList --- }

constructor TFontFallbackList.Create(const Description: TFontDescription; Selector: TFontSelector);
begin
  inherited Create;
  FDescription := Description;
  FSelector := Selector;
end;

{ the fonts belong to the garbage collector, so all that are remembered must be
  named here }
procedure TFontFallbackList.Trace(Visitor: TVisitor);
var Data: TFontData;
begin
  FDescription.Trace(Visitor);
  Visitor.Trace(FSelector);
  for Data in FFonts do Visitor.Trace(Data);
  Visitor.Trace(FPrimaryWithSpace);
  Visitor.Trace(FPrimaryWithDigitZero);
  Visitor.Trace(FPrimaryWithCjkWater);
  Visitor.Trace(FPrimaryForTabSize);
  Visitor.Trace(EmphasisMarkShape);
  inherited;
end;

function TFontFallbackList.IsValid: Boolean;
begin
  Result := not FIsInvalid;
end;

procedure TFontFallbackList.MarkInvalid;
begin
  FIsInvalid := True;
end;

{ the next that there is }
function TFontFallbackList.GetFontData: TFontData;
var Family: TFontFamily;
begin
  { the names in the style come first, one with each call }
  while FFamilyIndex < Length(FDescription.Family) do
  begin
    Family := FDescription.Family[FFamilyIndex];
    Inc(FFamilyIndex);
    Result := nil;
    { the selector knows @font-face and names such as serif }
    if FSelector <> nil then Result := FSelector.GetFontData(FDescription, Family);
    { then the fonts of the computer }
    if (Result = nil) and not Family.Name.IsEmpty then Result := FontCache.GetFontData(FDescription, Family.Name);
    if Result <> nil then Exit;
  end;
  { none is left: only the standard font of the settings can still come, and
    then something that always exists }
  FFamilyIndex := -1;
  if FSelector <> nil then
  begin
    Result := FSelector.GetFontData(FDescription, TFontFamily.Create(TAtomicString.Create('-webkit-standard'), True));
    if Result <> nil then Exit;
  end;
  Result := FontCache.GetLastResortFallbackFont(FDescription);
end;

{ finds fonts only when somebody asks for one so far back in the list }
function TFontFallbackList.FontDataAt(I: LongInt): TFontData;
begin
  { it was found before }
  if I < Length(FFonts) then Exit(FFonts[I]);
  { the list ended before }
  if FFamilyIndex < 0 then Exit(nil);
  Result := GetFontData;
  if Result = nil then Exit;
  Insert(Result, FFonts, Length(FFonts));
  { remembered, so that nobody has to go through all of them later }
  if Result.IsLoadingFallback then FHasLoadingFallback := True;
  if Result.IsCustomFont then FHasCustomFont := True;
end;

{ the font whose measures stand for all of the text: the first that is loaded
  and has the character C }
function TFontFallbackList.DeterminePrimary(C: LongInt; ShouldContainGlyph: Boolean): TSimpleFontData;
var ShouldLoad: Boolean; Data: TFontData; Segmented: TSegmentedFontData; I, J: LongInt;
begin
  ShouldLoad := True;
  I := -1;
  while True do
  begin
    Inc(I);
    Data := FontDataAt(I);
    if Data = nil then
    begin
      { all are loading, or there is none: the first will do }
      Data := FontDataAt(0);
      if Data <> nil then Exit(Data.FontDataForCharacter(C));
      Exit(FontCache.GetLastResortFallbackFont(FDescription));
    end;
    if Data.IsSegmented then Segmented := TSegmentedFontData(Data) else Segmented := nil;
    { a face for other characters can't be the first one }
    if (Segmented <> nil) and not Segmented.ContainsCharacter(C) then Continue;
    Result := Data.FontDataForCharacter(C);
    { the place where a missing glyph would show its box }
    if ShouldContainGlyph and (Result.GlyphForCharacter(C) = 0) then Continue;
    { a font that is there is the answer; the rest is about those that are not
      there yet }
    if not Result.IsLoadingFallback then Exit;
    if Segmented <> nil then
    begin
      { another face of the same family may be ready already }
      for J := 0 to Segmented.FaceCount - 1 do
        if not Segmented.FaceAt[J].FontData.IsLoadingFallback then Exit(Segmented.FaceAt[J].FontData);
      if Data.IsLoading then ShouldLoad := False;
    end;
    { only the first is loaded for this }
    if ShouldLoad then
    begin
      ShouldLoad := False;
      Result.CustomFontData.BeginLoadIfNeeded;
    end;
  end;
end;

{ the four that follow are found once and then kept }
function TFontFallbackList.PrimaryWithSpace: TSimpleFontData;
begin
  if FPrimaryWithSpace = nil then FPrimaryWithSpace := DeterminePrimary(kSpaceCharacter);
  Result := FPrimaryWithSpace;
end;

function TFontFallbackList.PrimaryWithDigitZero: TSimpleFontData;
begin
  if FPrimaryWithDigitZero = nil then FPrimaryWithDigitZero := DeterminePrimary(Ord('0'));
  Result := FPrimaryWithDigitZero;
end;

function TFontFallbackList.PrimaryWithCjkWater: TSimpleFontData;
begin
  if FPrimaryWithCjkWater = nil then FPrimaryWithCjkWater := DeterminePrimary(kCjkWaterCharacter);
  Result := FPrimaryWithCjkWater;
end;

function TFontFallbackList.PrimaryForTabSize: TSimpleFontData;
begin
  if FPrimaryForTabSize = nil then FPrimaryForTabSize := DeterminePrimary(kSpaceCharacter, True);
  Result := FPrimaryForTabSize;
end;

{ the features depend only on the style, so they are worked out once for all
  text in it }
procedure TFontFallbackList.ComputeFeatures;
begin
  FHasFeatures := True;
  FFeatures := FontFeaturesFromDescription(FDescription);
  FHasNonInitialFeatures := not FontFeaturesAreInitial(FFeatures) or (FDescription.VariantAlternates <> nil)
    or (FDescription.VariantCaps <> kCapsNormal);
end;

function TFontFallbackList.Features: THbFeatures;
begin
  if not FHasFeatures then ComputeFeatures;
  Result := FFeatures;
end;

function TFontFallbackList.HasNonInitialFeatures: Boolean;
begin
  { a font from the page may have features of its own, which are not known
    before it is asked }
  if FHasCustomFont then Exit(True);
  if not FHasFeatures then ComputeFeatures;
  Result := FHasNonInitialFeatures;
end;

function TFontFallbackList.ShouldSkipDrawing: Boolean;
var Data: TFontData;
begin
  { only then can there be one that hides its text }
  if FHasLoadingFallback then
    for Data in FFonts do
      if Data.ShouldSkipDrawing then Exit(True);
  Result := False;
end;

{ --- TFontFallbackMap --- }

constructor TFontFallbackMap.Create(Selector: TFontSelector);
begin
  inherited Create;
  FSelector := Selector;
end;

procedure TFontFallbackMap.Trace(Visitor: TVisitor);
var I: LongInt;
begin
  Visitor.Trace(FSelector);
  { weak: a list that no style uses any more may go }
  for I := 0 to High(FLists) do Visitor.TraceWeak(FLists[I]);
  inherited;
end;

{ the hash runs over on purpose }
{$push}{$Q-}{$R-}
function TFontFallbackMap.Get(const Description: TFontDescription): TFontFallbackList;
var Hash: LongWord; Entry: THashMap<LongWord, LongInt>.PEntry; I: LongInt; Lists: TArray<TFontFallbackList>;
begin
  Hash := Description.GetHash;
  while True do
  begin
    { the place is the hash; if another style sits there, the next one is
      tried }
    Entry := FPlaces.Find(Hash);
    if Entry = nil then Break;
    Result := FLists[Entry.Value];
    if (Result <> nil) and (Result.FDescription = Description) then Exit;
    Inc(Hash);
  end;
  { many styles come and go, so the table is put in order when it has doubled }
  if Length(FLists) >= FLimit then
  begin
    { without those that nobody has }
    Lists := FLists;
    FLists := nil;
    FPlaces.Clear;
    for I := 0 to High(Lists) do
      if Lists[I] <> nil then Put(Lists[I]);
    FLimit := Length(FLists) * 2 + 256;
  end;
  Result := TFontFallbackList.Create(Description, FSelector);
  Put(Result);
end;

{ only for a list that is known to be new }
procedure TFontFallbackMap.Put(List: TFontFallbackList);
var Hash: LongWord;
begin
  Hash := List.FDescription.GetHash;
  while FPlaces.Contains(Hash) do Inc(Hash);
  FPlaces.Set_(Hash, Length(FLists));
  Insert(List, FLists, Length(FLists));
end;
{$pop}

procedure TFontFallbackMap.InvalidateAll;
var List: TFontFallbackList;
begin
  for List in FLists do
    { whoever still holds one sees by this that it must ask for a new one }
    if List <> nil then List.MarkInvalid;
  FLists := nil;
  FPlaces.Clear;
end;

{ not all lists are touched when one font of the page arrives }
procedure TFontFallbackMap.FontsNeedUpdate(Reason: TFontInvalidationReason);
var I: LongInt; List: TFontFallbackList;
begin
  if Reason = kGeneralInvalidation then
  begin
    InvalidateAll;
    Exit;
  end;
  for I := 0 to High(FLists) do
  begin
    List := FLists[I];
    if List = nil then Continue;
    { a loaded font changes only those texts that waited for one }
    if (Reason = kFontFaceLoaded) and not List.HasLoadingFallback then Continue;
    { and one that is taken away only those that had one }
    if (Reason = kFontFaceDeleted) and not List.HasCustomFont then Continue;
    List.MarkInvalid;
    FLists[I] := nil;
  end;
end;

procedure TFontFallbackMap.FontCacheInvalidated;
begin
  InvalidateAll;
end;

{ --- TFontSelector --- }

constructor TFontSelector.Create;
begin
  inherited Create;
  Settings := TGenericFontFamilySettings.Create;
  { the settings of the system may change while the page is open }
  FontCache.AddClient(Self);
end;

procedure TFontSelector.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FMap);
  inherited;
end;

{ made late, as many selectors never shape any text }
function TFontSelector.GetMap: TFontFallbackMap;
begin
  if FMap = nil then FMap := TFontFallbackMap.Create(Self);
  Result := FMap;
end;

procedure TFontSelector.FontCacheInvalidated;
begin
  if FMap <> nil then FMap.InvalidateAll;
end;

{ this one knows only the general names; the selector of a document knows
  @font-face too }
function TFontSelector.GetFontData(const Description: TFontDescription; const Family: TFontFamily): TFontData;
var Name: TAtomicString;
begin
  Name := FamilyNameFromSettings(Description, Family);
  if Name.IsEmpty then Exit(nil);
  Result := FontCache.GetFontData(Description, Name);
end;

{ there is nothing to load for the fonts of the computer }
procedure TFontSelector.WillUseFontData(const Description: TFontDescription; const Family: TFontFamily;
  const Text: UnicodeString);
begin
end;

procedure TFontSelector.WillUseRange(const Description: TFontDescription; const Family: TAtomicString;
  Range: TFontDataForRangeSet);
begin
end;

{ turns a name such as serif into the name of a real family, by the script of
  the text }
function TFontSelector.FamilyNameFromSettings(const Description: TFontDescription;
  const Family: TFontFamily): TAtomicString;
var Script: UScriptCode; Name: UnicodeString; IsStandard: Boolean;
begin
  Name := Family.Name.Text;
  IsStandard := Description.GenericFamily in [kStandardFamily, kWebkitBodyFamily];
  Result := TAtomicString.Create('');
  { a name in quotes is a real one, even if it is spelled like a general one }
  if not IsStandard and not Family.IsGeneric and (Name <> '-webkit-standard') then Exit;
  if (Description.GenericFamily <> kWebkitBodyFamily) and (Name = '-webkit-standard') and not Family.IsGeneric then
    Exit;
  Script := Description.GetScript;
  { no name was given at all }
  if IsStandard then Exit(Settings.NameOf(kStandardFamily, Script));
  if Name = 'serif' then Result := Settings.NameOf(kSerifFamily, Script)
  else if Name = 'sans-serif' then Result := Settings.NameOf(kSansSerifFamily, Script)
  else if Name = 'cursive' then Result := Settings.NameOf(kCursiveFamily, Script)
  else if Name = 'fantasy' then Result := Settings.NameOf(kFantasyFamily, Script)
  else if Name = 'monospace' then Result := Settings.NameOf(kMonospaceFamily, Script)
  else if Name = '-webkit-standard' then Result := Settings.NameOf(kStandardFamily, Script)
  else if Name = 'math' then Result := Settings.Math(Script);
end;

{ --- TFontFallbackIterator --- }

class function TFontFallbackIterator.Create(List: TFontFallbackList;
  Priority: TFontFallbackPriority): TFontFallbackIterator;
begin
  Result.FList := List;
  Result.FPriority := Priority;
  Result.Reset;
end;

procedure TFontFallbackIterator.Reset;
begin
  FFontIndex := 0;
  FFaceIndex := 0;
  FStage := kFontGroupFonts;
  FAsked := nil;
  FReturned := nil;
  FFirstCandidate := nil;
  FLoading := nil;
end;

function TFontFallbackIterator.HasNext: Boolean;
{ false once even the box of the first font was given }
begin
  Result := FStage <> kOutOfLuck;
end;

{ whether Value is in List; these lists are short }
function Contains(const List: TArray<LongInt>; Value: LongInt): Boolean;
var Item: LongInt;
begin
  for Item in List do
    if Item = Value then Exit(True);
  Result := False;
end;

{ whether it is worth to load or use this face for the characters that are
  left }
function TFontFallbackIterator.RangeSetContributesForHint(const Hints: THintCharList;
  Face: TFontDataForRangeSet): Boolean;
var Hint: LongInt; Other: TFontDataForRangeSet; IsComing: Boolean;
begin
  for Hint in Hints do
  begin
    if not Face.Contains(Hint) then Continue;
    { one that is ready, or comes with the page itself, costs nothing }
    if not Face.IsPendingCustomFont or Face.IsPendingDataUrlCustomFont then Exit(True);
    { another one that is loading has it: no need for this one, too }
    IsComing := False;
    for Other in FLoading do IsComing := IsComing or Other.Contains(Hint);
    if not IsComing then Exit(True);
  end;
  Result := False;
end;

{ gives Candidate, or goes on if this typeface was given before }
function TFontFallbackIterator.UniqueOrNext(Candidate: TFontDataForRangeSet;
  const Hints: THintCharList): TFontDataForRangeSet;
var ID: LongInt;
begin
  { the system had no font for it }
  if Candidate.FontData = nil then Exit(Next(Hints));
  { the same typeface can come under two names, which would only repeat what
    failed }
  ID := LongInt(Candidate.FontData.PlatformData.Typeface.UniqueID);
  if Contains(FReturned, ID) then Exit(Next(Hints));
  { with only some of its characters it may come again }
  if Candidate.IsEntireRange then Insert(ID, FReturned, Length(FReturned));
  { kept for the end, when its box has to stand for the missing character }
  if FFirstCandidate = nil then FFirstCandidate := Candidate;
  Result := Candidate;
end;

{ going through all characters costs time, so it is only asked for where faces
  have ranges }
function TFontFallbackIterator.NeedsHintList: Boolean;
var Data: TFontData;
begin
  if FStage = kSegmentedFace then Exit(True);
  if FStage <> kFontGroupFonts then Exit(False);
  Data := FList.FontDataAt(FFontIndex);
  Result := (Data <> nil) and Data.IsSegmented;
end;

{ asks the system for a font that has one of these characters }
function TFontFallbackIterator.UniqueSystemFontForHintList(const Hints: THintCharList): TSimpleFontData;
var Hint, I: LongInt;
begin
  { nothing is left to look for }
  if Hints = nil then Exit(nil);
  { one that says which language it is }
  Hint := Hints[0];
  for I := 1 to High(Hints) do
    if HasLikelyScript(Hints[I]) then
    begin
      Hint := Hints[I];
      Break;
    end;
  { asking twice for the same character would give the same font }
  if (Hint = 0) or Contains(FAsked, Hint) then Exit(nil);
  Insert(Hint, FAsked, Length(FAsked));
  Result := FontCache.FallbackFontForCharacter(FList.FDescription, Hint);
end;

{ the stages: fonts of the style, a face of one of them, fonts of the system,
  and last the first font again }
function TFontFallbackIterator.Next(const Hints: THintCharList): TFontDataForRangeSet;
var Data: TFontData; Font: TSimpleFontData; Segmented: TSegmentedFontData; Face: TFontDataForRangeSet;
begin
  case FStage of
    kOutOfLuck: Exit(TFontDataForRangeSet.Create);
    { pictures want a font with pictures before anything else }
    kFallbackPriorityFonts:
    begin
      FStage := kSystemFonts;
      Font := FontCache.FallbackFontForCharacter(FList.FDescription, Hints[0], FPriority);
      Exit(UniqueOrNext(TFontDataForRangeSet.Create(Font), Hints));
    end;
    kSystemFonts:
    begin
      Font := UniqueSystemFontForHintList(Hints);
      if Font = nil then
      begin
        { the system knows none either }
        FStage := kFirstCandidateForNotdefGlyph;
        Font := FontCache.GetLastResortFallbackFont(FList.FDescription);
      end;
      Exit(UniqueOrNext(TFontDataForRangeSet.Create(Font), Hints));
    end;
    kFirstCandidateForNotdefGlyph:
    begin
      { with its box for characters that it hasn't }
      FStage := kOutOfLuck;
      if FFirstCandidate = nil then Exit(TFontDataForRangeSet.Create);
      Exit(FFirstCandidate);
    end;
  end;
  Data := FList.FontDataAt(FFontIndex);
  { the list of the style is at its end }
  if Data = nil then
  begin
    if IsNonTextFallbackPriority(FPriority) then FStage := kFallbackPriorityFonts else FStage := kSystemFonts;
    Exit(Next(Hints));
  end;
  if not Data.IsSegmented then
  begin
    { while it is loading, one of those behind it takes its place }
    Inc(FFontIndex);
    if Data.IsLoading then Exit(Next(Hints));
    Exit(UniqueOrNext(TFontDataForRangeSet.Create(TSimpleFontData(Data)), Hints));
  end;
  Segmented := TSegmentedFontData(Data);
  { the first face of this family }
  if FStage <> kSegmentedFace then
  begin
    FFaceIndex := 0;
    FStage := kSegmentedFace;
  end;
  Face := Segmented.FaceAt[FFaceIndex];
  { this one is used up, whatever comes of it }
  Inc(FFaceIndex);
  { the last one: go on with the next family after it }
  if FFaceIndex = Segmented.FaceCount then
  begin
    FStage := kFontGroupFonts;
    Inc(FFontIndex);
  end;
  { a face without any of the characters is not even loaded }
  if RangeSetContributesForHint(Hints, Face) then
  begin
    { this is what makes a font from the page come over the network }
    if Face.FontData.CustomFontData <> nil then Face.FontData.CustomFontData.BeginLoadIfNeeded;
    if not Face.FontData.IsLoading then Exit(UniqueOrNext(Face, Hints));
    { remembered, so that no second one is loaded for the same characters }
    Insert(Face, FLoading, Length(FLoading));
  end;
  Result := Next(Hints);
end;

{ two that stand at the same place will give the same fonts }
class operator TFontFallbackIterator.Equal(const A, B: TFontFallbackIterator): Boolean;
var I: LongInt;
begin
  Result := (A.FStage = B.FStage) and (A.FPriority = B.FPriority) and (A.FFontIndex = B.FFontIndex)
    and (A.FFaceIndex = B.FFaceIndex) and (A.FList = B.FList) and (Length(A.FAsked) = Length(B.FAsked))
    and (Length(A.FReturned) = Length(B.FReturned)) and (Length(A.FLoading) = Length(B.FLoading));
  if not Result then Exit;
  for I := 0 to High(A.FAsked) do Result := Result and (A.FAsked[I] = B.FAsked[I]);
  for I := 0 to High(A.FReturned) do Result := Result and (A.FReturned[I] = B.FReturned[I]);
  for I := 0 to High(A.FLoading) do Result := Result and (A.FLoading[I] = B.FLoading[I]);
end;

{ --- TTabSize --- }

class function TTabSize.Create(AValue: Single; AnIsSpaces: Boolean): TTabSize;
begin
  Result.Value := AValue;
  Result.IsSpaces := AnIsSpaces;
end;

{ a number of spaces grows with letter-spacing and word-spacing, a length does
  not }
function TTabSize.GetPixelSize(SpaceWidth, LetterSpacing, WordSpacing: Single): Single;
begin
  Result := Value;
  if IsSpaces then Result := Value * (SpaceWidth + LetterSpacing + WordSpacing);
end;

class operator TTabSize.Equal(const A, B: TTabSize): Boolean;
begin
  Result := (A.Value = B.Value) and (A.IsSpaces = B.IsSpaces);
end;

{ --- TFont --- }

constructor TFont.Create(const Description: TFontDescription; Selector: TFontSelector);
begin
  inherited Create;
  FDescription := Description;
  FSelector := Selector;
end;

procedure TFont.Trace(Visitor: TVisitor);
begin
  FDescription.Trace(Visitor);
  Visitor.Trace(FSelector);
  Visitor.Trace(FList);
  inherited;
end;

var
  { for fonts without a selector }
  PlainMap: TPersistent<TFontFallbackMap>;

function TFont.FallbackList: TFontFallbackList;
begin
  if (FList <> nil) and FList.IsValid then Exit(FList);
  { all fonts of one document share a map, so that the same style is looked up
    once }
  if FSelector <> nil then FList := FSelector.FallbackMap.Get(FDescription)
  else
  begin
    if PlainMap.Obj = nil then
    begin
      PlainMap.Obj := TFontFallbackMap.Create(nil);
      FontCache.AddClient(PlainMap.Obj);
    end;
    FList := PlainMap.Obj.Get(FDescription);
  end;
  Result := FList;
end;

function TFont.GetDescription: PFontDescription;
begin
  Result := @FDescription;
end;

{ the same list means the same style; only without lists do the styles have to
  be compared }
function TFont.IsEqual(Other: TFont): Boolean;
begin
  if (FList <> nil) and FList.IsValid and (Other.FList <> nil) and Other.FList.IsValid then Exit(FList = Other.FList);
  Result := (FSelector = Other.FSelector) and (FDescription = Other.FDescription);
end;

function TFont.CreateFallbackIterator(Priority: TFontFallbackPriority): TFontFallbackIterator;
begin
  Result := TFontFallbackIterator.Create(FallbackList, Priority);
end;

function TFont.PrimaryFont: TSimpleFontData;
begin
  Result := FallbackList.PrimaryWithSpace;
end;

function TFont.PrimaryFontWithDigitZero: TSimpleFontData;
begin
  Result := FallbackList.PrimaryWithDigitZero;
end;

function TFont.PrimaryFontWithCjkWater: TSimpleFontData;
begin
  Result := FallbackList.PrimaryWithCjkWater;
end;

function TFont.PrimaryFontForTabSize: TSimpleFontData;
begin
  Result := FallbackList.PrimaryForTabSize;
end;

function TFont.SpaceWidth: Single;
begin
  Result := PrimaryFont.SpaceWidth + FDescription.LetterSpacing;
end;

{ False if tabs have no width; then Width is only the space between letters }
function TFont.TabWidthInternal(FontData: TSimpleFontData; const TabSize: TTabSize; out Width: Single): Boolean;
var LetterSpacing: Single;
begin
  LetterSpacing := FDescription.LetterSpacing;
  Width := 0;
  if FontData <> nil then
    Width := TabSize.GetPixelSize(FontData.SpaceWidth, LetterSpacing, FDescription.WordSpacing);
  Result := Width <> 0;
  if not Result then Width := LetterSpacing;
end;

function TFont.TabWidth(FontData: TSimpleFontData; const TabSize: TTabSize): Single;
begin
  TabWidthInternal(FontData, TabSize, Result);
end;

{ to the next stop: tabs stand at multiples of Width from the beginning of the
  line }
function TFont.TabWidth(FontData: TSimpleFontData; const TabSize: TTabSize; Position: Single): Single;
var Width, Past: Single;
begin
  Width := TabWidth(FontData, TabSize);
  if Width = 0 then Exit(FDescription.LetterSpacing);
  Past := Fmod(Position, Width);
  { the remainder of a negative position is negative too }
  if Past < 0 then Past := Past + Width;
  Result := Width - Past;
  { less than half a space is no gap }
  if Result < FontData.SpaceWidth / 2 then Result := Result + Width;
end;

function TFont.TabWidth(const TabSize: TTabSize; const Position: TLayoutUnit): TLayoutUnit;
var FontData: TSimpleFontData; Width, Past: Single;
begin
  FontData := PrimaryFont;
  if not TabWidthInternal(FontData, TabSize, Width) then Exit(TLayoutUnit.FromFloatCeil(Width));
  Past := Fmod(Position.ToFloat, Width);
  if Past < 0 then Past := Past + Width;
  { rounded down, so that the line does not grow over the stop }
  Result := TLayoutUnit.FromFloatFloor(Width - Past);
  if Result.ToFloat < FontData.SpaceWidth / 2 then Result := TLayoutUnit.Clamp(Result + Width);
end;

function TFont.TextAutoSpaceInlineSize: Single;
begin
  Result := PrimaryFont.TextAutoSpaceInlineSize;
end;

function TFont.Features: THbFeatures;
begin
  Result := FallbackList.Features;
end;

function TFont.HasNonInitialFeatures: Boolean;
begin
  Result := FallbackList.HasNonInitialFeatures;
end;

{ tells the selector which characters are coming, so that it can begin to load }
procedure TFont.WillUseFontData(const Text: UnicodeString);
begin
  if (FSelector = nil) or (FDescription.Family = nil) or FDescription.Family[0].Name.IsEmpty then Exit;
  FSelector.WillUseFontData(FDescription, FDescription.Family[0], Text);
end;

{ a font without a list was not used yet, so nothing can be out of date }
function TFont.IsFallbackValid: Boolean;
begin
  Result := (FList = nil) or FList.IsValid;
end;

function TFont.ShouldSkipDrawing: Boolean;
begin
  Result := (FList <> nil) and FallbackList.ShouldSkipDrawing;
end;

function TFont.HasCustomFont: Boolean;
begin
  Result := (FList <> nil) and FallbackList.HasCustomFont;
end;

end.
