{ blink.font_cache - the fonts of this computer: by the name of a family, and by
  a character that no family of the page has. After Chromium 150's third_party/
  blink/renderer/platform/fonts/: font_cache.cc, skia/font_cache_skia.cc, linux/
  font_cache_linux.cc, font_platform_data_cache.cc, font_data_cache.cc,
  alternate_font_family.h and generic_font_family_settings.cc. Copyright (C)
  2006, 2008 Apple Inc., 2006, 2007, 2008, 2009, 2011, 2012 Google Inc., 2007
  Nicholas Shanks, 2013 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE and licences/blink-apple.txt.

  Every system has the way that Chromium has on Linux: a font manager that knows
  files, and that finds a font for a character by itself.

  What is different here:
  - the font manager is given to the cache, there is none for the whole system
  - a font for a character comes as a typeface, not as the name of a file
  - @font-face's local() asks the font manager and not a table of its own }
unit blink.font_cache;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.hash_map, blink.atomic_string, icu.uscript, blink.font_description, blink.simple_font_data,
  blink.run_segmenter, skia.typeface, skia.font_manager;

type
  { the names that serif and its like stand for, for each script }
  TGenericFontFamilySettings = record
  private type
    TNames = THashMap<UScriptCode, UnicodeString>;
  private
    FNames: array[kStandardFamily..kFantasyFamily] of TNames;
    FMath: TNames;
  public
    procedure Update(Family: TGenericFamilyType; const Name: TAtomicString; Script: UScriptCode = USCRIPT_COMMON);
    procedure UpdateMath(const Name: TAtomicString; Script: UScriptCode = USCRIPT_COMMON);
    { that of the script, or else that for all }
    function NameOf(Family: TGenericFamilyType; Script: UScriptCode = USCRIPT_COMMON): TAtomicString;
    function Math(Script: UScriptCode = USCRIPT_COMMON): TAtomicString;
    { what Chromium has if nobody changes it }
    class function Create: TGenericFontFamilySettings; static;
  end;

  TAlternateFontName = (
    { Arial for Helvetica and the like }
    kAllowAlternate,
    kNoAlternate, kLastResort);

  { keeps what others keep, too, and forgets it with them }
  TWeakCache = record
  private
    FPlaces: THashMap<RawByteString, LongInt>;
    FValues: TArray<TGarbageCollected>;
    FLimit: LongInt;
    procedure Sweep;
  public
    procedure Trace(Visitor: TVisitor);
    function Find(const Key: RawByteString): TGarbageCollected;
    procedure Put(const Key: RawByteString; Value: TGarbageCollected);
    procedure Clear;
  end;

  { is told when all fonts have changed }
  TFontCacheClient = class(TGarbageCollected)
  public
    procedure FontCacheInvalidated; virtual; abstract;
  end;

  TFontCache = class(TGarbageCollected)
  private const
    { so many fonts stay here even if nobody else has them }
    kMaxStrong = 64;
  private
    FFontManager: TSkFontManager;
    FSystemFontFamily: TAtomicString;
    FPlatformData, FFontData: TWeakCache;
    FStrong: array[0..kMaxStrong - 1] of TSimpleFontData;
    FClients: TArray<TFontCacheClient>;
    { the font found for a character serves later in every language, as with content/child/
      child_process_sandbox_support_impl_linux.cc }
    FTypefaceOf: THashMap<LongInt, TSkTypeface>;
    procedure SetFontManager(Value: TSkFontManager);
    function CreateFontPlatformData(const Description: TFontDescription; Typeface: TSkTypeface;
      const Name: UnicodeString): TFontPlatformData;
    function FallbackOnStandardFontStyle(const Description: TFontDescription; C: LongInt): TSimpleFontData;
    function PlatformFallbackFontForCharacter(const Description: TFontDescription; C: LongInt;
      Priority: TFontFallbackPriority): TSimpleFontData;
  public
    procedure Trace(Visitor: TVisitor); override;
    { nil if there is no such family }
    function GetFontPlatformData(const Description: TFontDescription; const Family: TAtomicString;
      Alternate: TAlternateFontName = kAllowAlternate): TFontPlatformData; overload;
    function GetFontPlatformData(const Description: TFontDescription; Typeface: TSkTypeface): TFontPlatformData;
      overload;
    function GetFontData(const Description: TFontDescription; const Family: TAtomicString;
      Alternate: TAlternateFontName = kAllowAlternate): TSimpleFontData;
    function FontDataFromFontPlatformData(PlatformData: TFontPlatformData;
      SubpixelAscentDescent: Boolean = False): TSimpleFontData;
    { nil if no font has it }
    function FallbackFontForCharacter(const Description: TFontDescription; C: LongInt;
      Priority: TFontFallbackPriority = kPriorityText): TSimpleFontData;
    { some font }
    function GetLastResortFallbackFont(const Description: TFontDescription): TSimpleFontData;
    function IsPlatformFamilyMatchAvailable(const Description: TFontDescription; const Family: TAtomicString): Boolean;
    procedure AddClient(Client: TFontCacheClient);
    { forgets all }
    procedure Invalidate;
    { whoever gives it keeps it }
    property FontManager: TSkFontManager read FFontManager write SetFontManager;
    { what system-ui stands for }
    property SystemFontFamily: TAtomicString read FSystemFontFamily write FSystemFontFamily;
  end;

{ all on which a TFontPlatformData depends, but not the font itself }
function FontCacheKey(const Description: TFontDescription): RawByteString;
{ the only one }
function FontCache: TFontCache;
{ another name for the same font, or empty }
function AlternateFamilyName(const Family: TAtomicString): TAtomicString;

implementation

uses blink.string_functions, blink.font_selection_types, blink.layout_locale, blink.character;

{ --- TGenericFontFamilySettings --- }

procedure TGenericFontFamilySettings.Update(Family: TGenericFamilyType; const Name: TAtomicString;
  Script: UScriptCode);
begin
  { an empty name takes the setting back }
  if Name.IsEmpty then FNames[Family].Erase(Script) else FNames[Family].Set_(Script, Name.Text);
end;

procedure TGenericFontFamilySettings.UpdateMath(const Name: TAtomicString; Script: UScriptCode);
begin
  if Name.IsEmpty then FMath.Erase(Script) else FMath.Set_(Script, Name.Text);
end;

{ a script without a name of its own uses that for all scripts }
function TGenericFontFamilySettings.NameOf(Family: TGenericFamilyType; Script: UScriptCode): TAtomicString;
begin
  if FNames[Family].Contains(Script) then Result := TAtomicString.Create(FNames[Family].At(Script))
  else Result := TAtomicString.Create(FNames[Family].At(USCRIPT_COMMON));
end;

function TGenericFontFamilySettings.Math(Script: UScriptCode): TAtomicString;
begin
  if FMath.Contains(Script) then Result := TAtomicString.Create(FMath.At(Script))
  else Result := TAtomicString.Create(FMath.At(USCRIPT_COMMON));
end;

{ the names of Chromium on Linux, before a user changes any }
class function TGenericFontFamilySettings.Create: TGenericFontFamilySettings;
begin
  Result := Default(TGenericFontFamilySettings);
  Result.Update(kStandardFamily, TAtomicString.Create('Times New Roman'));
  Result.Update(kSerifFamily, TAtomicString.Create('Times New Roman'));
  Result.Update(kSansSerifFamily, TAtomicString.Create('Arial'));
  Result.Update(kMonospaceFamily, TAtomicString.Create('Courier New'));
  Result.Update(kCursiveFamily, TAtomicString.Create('Script'));
  Result.Update(kFantasyFamily, TAtomicString.Create('Impact'));
  Result.UpdateMath(TAtomicString.Create('Latin Modern Math'));
end;

{ --- TWeakCache --- }

{ the collector writes nil where nobody else kept the value }
procedure TWeakCache.Trace(Visitor: TVisitor);
var I: LongInt;
begin
  for I := 0 to High(FValues) do Visitor.TraceWeak(FValues[I]);
end;

{ nil also if it was there and is gone by now }
function TWeakCache.Find(const Key: RawByteString): TGarbageCollected;
var Entry: THashMap<RawByteString, LongInt>.PEntry;
begin
  Entry := FPlaces.Find(Key);
  if Entry = nil then Result := nil else Result := FValues[Entry.Value];
end;

{ a key whose value is gone gets the new one in the same place }
procedure TWeakCache.Put(const Key: RawByteString; Value: TGarbageCollected);
var Entry: THashMap<RawByteString, LongInt>.PEntry;
begin
  Entry := FPlaces.Find(Key);
  if Entry <> nil then
  begin
    FValues[Entry.Value] := Value;
    Exit;
  end;
  { not at every insertion, as going through all costs time }
  if Length(FValues) >= FLimit then Sweep;
  FPlaces.Set_(Key, Length(FValues));
  Insert(Value, FValues, Length(FValues));
end;

{ leaves out those that are gone }
procedure TWeakCache.Sweep;
var Entry: THashMap<RawByteString, LongInt>.PEntry; Old: THashMap<RawByteString, LongInt>;
  Values: TArray<TGarbageCollected>;
begin
  Old := FPlaces;
  Values := FValues;
  Clear;
  for Entry in Old do
    if Values[Entry.Value] <> nil then
    begin
      FPlaces.Set_(Entry.Key, Length(FValues));
      Insert(Values[Entry.Value], FValues, Length(FValues));
    end;
  { room to double before it is swept again }
  FLimit := Length(FValues) * 2 + 256;
end;

procedure TWeakCache.Clear;
begin
  FPlaces.Clear;
  FValues := nil;
end;

{ --- keys --- }

procedure AddBytes(var Key: RawByteString; const Value; Size: LongInt);
var Before: LongInt;
begin
  Before := Length(Key);
  SetLength(Key, Before + Size);
  Move(Value, Key[Before + 1], Size);
end;

procedure AddNumber(var Key: RawByteString; Value: LongWord); inline;
begin
  AddBytes(Key, Value, 4);
end;

{ with their number first, so that two lists in a row can't be taken for one
  another }
procedure AddFeatures(var Key: RawByteString; const Features: TArray<TFontFeatureValue>);
begin
  AddNumber(Key, Length(Features));
  if Features <> nil then AddBytes(Key, Features[0], Length(Features) * SizeOf(TFontFeatureValue));
end;

function FontCacheKey(const Description: TFontDescription): RawByteString;
var Size: Single; Hundredths: QWord;
begin
  Result := '';
  { the size counts in hundredths, as sizes closer than that are the same font }
  Size := Description.EffectiveFontSize * 100;
  { what is too large for the number gives one key for all }
  if Size < 4294967293 then Hundredths := Trunc(Size) else Hundredths := 4294967293;
  AddNumber(Result, LongWord(Hundredths));
  { all that needs only a few bits goes into one number, each at its own place }
  AddNumber(Result, LongWord(Ord(Description.VariantEmoji) shl 10 or Ord(Description.SyntheticItalicAllowed) shl 9
    or Ord(Description.SyntheticBoldAllowed) shl 8 or Ord(Description.OpticalSizing) shl 7
    or Ord(Description.SyntheticItalic) shl 6 or Ord(Description.SyntheticBold) shl 5
    or Ord(Description.TextRendering) shl 3 or Ord(Description.Orientation) shl 1));
  AddNumber(Result, Word(Description.Weight.RawValue) or LongWord(Word(Description.Stretch.RawValue)) shl 16);
  AddNumber(Result, Word(Description.Style.RawValue)
    or LongWord(Ord(Description.SizeAdjust.Metric) or Ord(Description.SizeAdjust.IsFromFont) shl 4) shl 16);
  AddBytes(Result, Description.SizeAdjust.Value, 4);
  AddNumber(Result, Length(Description.VariationSettings));
  if Description.VariationSettings <> nil then
    AddBytes(Result, Description.VariationSettings[0],
      Length(Description.VariationSettings) * SizeOf(TFontVariationAxis));
  AddFeatures(Result, Description.VariantAlternates);
  AddFeatures(Result, Description.DescriptorFeatures);
end;

{ the same for a font that was found, for which the typeface says more than the
  name }
function KeyOfPlatformData(PlatformData: TFontPlatformData): RawByteString;
begin
  Result := '';
  AddNumber(Result, PlatformData.Typeface.UniqueID);
  AddBytes(Result, PlatformData.Size, 4);
  AddNumber(Result, LongWord(Ord(PlatformData.SyntheticBold) or Ord(PlatformData.SyntheticItalic) shl 1
    or Ord(PlatformData.TextRendering) shl 2 or Ord(PlatformData.Orientation) shl 4
    or Ord(PlatformData.IsOnWholePixels) shl 8));
  AddFeatures(Result, PlatformData.ResolvedFeatures);
end;

{ --- TFontCache --- }

var
  TheCache: TPersistent<TFontCache>;

{ made on first use, and then the same for the whole program }
function FontCache: TFontCache;
begin
  if TheCache.Obj = nil then TheCache.Obj := TFontCache.Create;
  Result := TheCache.Obj;
end;

{ the other name works in both directions }
function AlternateFamilyName(const Family: TAtomicString): TAtomicString;
const
  kPairs: array[0..2, 0..1] of UnicodeString = (('courier', 'Courier New'), ('times', 'Times New Roman'),
    ('arial', 'Helvetica'));
var I: LongInt; Name: UnicodeString;
begin
  Name := ToAsciiLowerString(Family.Text);
  for I := 0 to High(kPairs) do
  begin
    if Name = kPairs[I, 0] then Exit(TAtomicString.Create(kPairs[I, 1]));
    if Name = ToAsciiLowerString(kPairs[I, 1]) then
      case I of
        0: Exit(TAtomicString.Create('Courier'));
        1: Exit(TAtomicString.Create('Times'));
        2: Exit(TAtomicString.Create('Arial'));
      end;
  end;
  Result := TAtomicString.Create('');
end;

procedure TFontCache.Trace(Visitor: TVisitor);
var I: LongInt;
begin
  FPlatformData.Trace(Visitor);
  FFontData.Trace(Visitor);
  for I := 0 to High(FStrong) do Visitor.Trace(FStrong[I]);
  for I := 0 to High(FClients) do Visitor.TraceWeak(FClients[I]);
  inherited;
end;

{ with another manager everything that was found so far is wrong }
procedure TFontCache.SetFontManager(Value: TSkFontManager);
begin
  FFontManager := Value;
  FTypefaceOf.Clear;
  Invalidate;
end;

{ the place of a client that is gone is used again }
procedure TFontCache.AddClient(Client: TFontCacheClient);
var I: LongInt;
begin
  for I := 0 to High(FClients) do
    if FClients[I] = nil then
    begin
      FClients[I] := Client;
      Exit;
    end;
  Insert(Client, FClients, Length(FClients));
end;

{ everybody who holds fonts has to look for them again }
procedure TFontCache.Invalidate;
var Client: TFontCacheClient;
begin
  FPlatformData.Clear;
  FFontData.Clear;
  FillChar(FStrong, SizeOf(FStrong), 0);
  for Client in FClients do
    if Client <> nil then Client.FontCacheInvalidated;
end;

{ decides what must be imitated because the typeface itself does not have it }
function TFontCache.CreateFontPlatformData(const Description: TFontDescription; Typeface: TSkTypeface;
  const Name: UnicodeString): TFontPlatformData;
var Bold, Italic: Boolean;
begin
  { there was no such font }
  if Typeface = nil then Exit(nil);
  { bold by drawing it thicker: when the style wants much more weight than there
    is }
  Bold := ((Description.Weight > TFontSelectionValue.Create(200 + Typeface.FontStyle.Weight))
    or Description.SyntheticBold) and Description.SyntheticBoldAllowed;
  { slanted by tilting it: when the style wants italic and the typeface is
    upright }
  Italic := (((Description.Style = kItalicSlopeValue) and not Typeface.IsItalic) or Description.SyntheticItalic)
    and Description.SyntheticItalicAllowed;
  Result := TFontPlatformData.Create(Typeface, Name, Description.EffectiveFontSize, Bold, Italic,
    Description.TextRendering, Description.ResolveFontFeatures, Description.Orientation);
end;

function TFontCache.GetFontPlatformData(const Description: TFontDescription;
  const Family: TAtomicString; Alternate: TAlternateFontName): TFontPlatformData;
var Key: RawByteString; Name: UnicodeString; Other: TAtomicString;
begin
  { names of families don't care about capitals }
  Name := ToAsciiLowerString(Family.Text);
  { stands for whatever the system uses itself }
  if Name = 'system-ui' then
  begin
    if FSystemFontFamily.IsEmpty or (FSystemFontFamily.Text = 'system-ui') then Exit(nil);
    Exit(GetFontPlatformData(Description, FSystemFontFamily, kNoAlternate));
  end;
  { the letter says that a name follows, not the number of a typeface }
  Key := FontCacheKey(Description) + 'n';
  if Name <> '' then AddBytes(Key, Name[1], Length(Name) * 2);
  Result := TFontPlatformData(FPlatformData.Find(Key));
  if (Result <> nil) or (FFontManager = nil) then Exit;
  { now the computer is asked }
  Result := CreateFontPlatformData(Description,
    FFontManager.MatchFamilyStyle(Family.Text, Description.SkiaFontStyle), Family.Text);
  { no family of that name: another name for the same kind of font may exist }
  if (Result = nil) and (Alternate <> kNoAlternate) then
  begin
    Other := AlternateFamilyName(Family);
    if not Other.IsEmpty then Result := GetFontPlatformData(Description, Other, kNoAlternate);
  end;
  if Result <> nil then FPlatformData.Put(Key, Result);
end;

function TFontCache.GetFontPlatformData(const Description: TFontDescription;
  Typeface: TSkTypeface): TFontPlatformData;
var Key: RawByteString;
begin
  Key := FontCacheKey(Description) + 't';
  { a typeface that is given is known by its number }
  AddNumber(Key, Typeface.UniqueID);
  Result := TFontPlatformData(FPlatformData.Find(Key));
  if Result <> nil then Exit;
  Result := CreateFontPlatformData(Description, Typeface, '');
  FPlatformData.Put(Key, Result);
end;

{ one object for each font, so that its measures and shaped words are kept only
  once }
function TFontCache.FontDataFromFontPlatformData(PlatformData: TFontPlatformData;
  SubpixelAscentDescent: Boolean): TSimpleFontData;
var Key: RawByteString; I: LongInt;
begin
  { it goes on that there is none }
  if PlatformData = nil then Exit(nil);
  Key := KeyOfPlatformData(PlatformData);
  Result := TSimpleFontData(FFontData.Find(Key));
  if Result = nil then
  begin
    Result := TSimpleFontData.Create(PlatformData, nil, SubpixelAscentDescent, TFontMetricsOverride.None);
    FFontData.Put(Key, Result);
  end;
  { to the front }
  I := 0;
  while (I < High(FStrong)) and (FStrong[I] <> Result) and (FStrong[I] <> nil) do Inc(I);
  Move(FStrong[0], FStrong[1], I * SizeOf(Pointer));
  FStrong[0] := Result;
end;

function TFontCache.GetFontData(const Description: TFontDescription; const Family: TAtomicString;
  Alternate: TAlternateFontName): TSimpleFontData;
begin
  Result := FontDataFromFontPlatformData(GetFontPlatformData(Description, Family, Alternate),
    Description.SubpixelAscentDescent);
end;

function TFontCache.IsPlatformFamilyMatchAvailable(const Description: TFontDescription;
  const Family: TAtomicString): Boolean;
begin
  Result := GetFontPlatformData(Description, Family, kNoAlternate) <> nil;
end;

{ the first family of the page has the character, but not in bold or italic }
function TFontCache.FallbackOnStandardFontStyle(const Description: TFontDescription; C: LongInt): TSimpleFontData;
var Substitute: TFontDescription; Found, Data: TFontPlatformData; Family: TAtomicString;
begin
  Substitute := Description;
  Substitute.Style := kNormalSlopeValue;
  Substitute.Weight := kNormalWeightValue;
  if Substitute.Family = nil then Family := TAtomicString.Create('') else Family := Substitute.Family[0].Name;
  Found := GetFontPlatformData(Substitute, Family);
  if (Found = nil) or not Found.FontContainsCharacter(C) then Exit(nil);
  { a copy, as the one that was found is shared }
  Data := TFontPlatformData.CreateScaled(Found, Found.Size);
  Data.SyntheticBold := (Description.Weight >= kBoldThreshold) and Description.SyntheticBoldAllowed;
  Data.SyntheticItalic := (Description.Style = kItalicSlopeValue) and Description.SyntheticItalicAllowed;
  Result := FontDataFromFontPlatformData(Data);
end;

{ asks the system for a font with this character, and makes it fit the style }
function TFontCache.PlatformFallbackFontForCharacter(const Description: TFontDescription; C: LongInt;
  Priority: TFontFallbackPriority): TSimpleFontData;
const
  { a family }
  kFamilyCharacter = $1F46A;
  kColorEmojiLocale = 'und-Zsye';
var Typeface: TSkTypeface; Changed: TFontDescription; Found, Data: TFontPlatformData; Bold, Italic: Boolean;
  Locale: RawByteString;
begin
  { all pictures come from the font for pictures, so one that has them all is
    looked for }
  if IsEmojiPresentationEmoji(Priority) then
  begin
    C := kFamilyCharacter;
    Locale := kColorEmojiLocale;
  end
  else
  begin
    { the font of the page itself in upright and light is better than a strange
      one }
    if (Description.Style = kItalicSlopeValue) or (Description.Weight >= kBoldThreshold) then
    begin
      Result := FallbackOnStandardFontStyle(Description, C);
      if Result <> nil then Exit;
    end;
    Locale := RawByteString(Description.LocaleOrDefault.LocaleString.Text);
  end;
  { asking the system takes long, so the answer is kept }
  if FTypefaceOf.Contains(C) then
    Typeface := FTypefaceOf.At(C)
  else
  begin
    { the language decides between Chinese and Japanese forms of a letter }
    Typeface := FFontManager.MatchCharacter(C, Locale);
    if Typeface = nil then Exit(nil);
    FTypefaceOf.Insert(C, Typeface);
  end;
  { what the font has already must not be imitated too }
  Changed := Description;
  Bold := False;
  Italic := False;
  { it is bold anyway: ask for it as such }
  if Typeface.IsBold and (Changed.Weight < kBoldThreshold) then Changed.Weight := kBoldWeightValue;
  { it is not: draw it thicker }
  if not Typeface.IsBold and (Changed.Weight >= kBoldThreshold) and Description.SyntheticBoldAllowed then
  begin
    Bold := True;
    Changed.Weight := kNormalWeightValue;
  end;
  { and the same for italic }
  if Typeface.IsItalic and (Changed.Style = kNormalSlopeValue) then Changed.Style := kItalicSlopeValue;
  if not Typeface.IsItalic and (Changed.Style = kItalicSlopeValue) and Description.SyntheticItalicAllowed then
  begin
    Italic := True;
    Changed.Style := kNormalSlopeValue;
  end;
  Found := GetFontPlatformData(Changed, Typeface);
  if Found = nil then Exit(nil);
  { a copy, because the shared one must not be changed }
  Data := TFontPlatformData.CreateScaled(Found, Found.Size);
  Data.SyntheticBold := Bold;
  Data.SyntheticItalic := Italic;
  Result := FontDataFromFontPlatformData(Data);
end;

{ nobody can know what such a character should look like }
function TFontCache.FallbackFontForCharacter(const Description: TFontDescription; C: LongInt;
  Priority: TFontFallbackPriority): TSimpleFontData;
begin
  if IsPrivateUse(C) or IsNonCharacter(C) or (FFontManager = nil) then Exit(nil);
  Result := PlatformFallbackFontForCharacter(Description, C, Priority);
end;

{ text must be shown in something, so ever more general names are tried }
function TFontCache.GetLastResortFallbackFont(const Description: TFontDescription): TSimpleFontData;
const
  kNames: array[TGenericFamilyType] of UnicodeString = ('', '', '', 'serif', 'sans-serif', 'monospace', 'cursive',
    'fantasy');
var Data: TFontPlatformData;
begin
  Data := GetFontPlatformData(Description, TAtomicString.Create(kNames[Description.GenericFamily]), kLastResort);
  if Data = nil then Data := GetFontPlatformData(Description, TAtomicString.Create('sans'), kLastResort);
  if Data = nil then Data := GetFontPlatformData(Description, TAtomicString.Create('Arial'), kLastResort);
  { at last whatever font there is }
  if (Data = nil) and (FFontManager <> nil) then
    Data := CreateFontPlatformData(Description, FFontManager.MatchAny(Description.SkiaFontStyle), '');
  Result := FontDataFromFontPlatformData(Data);
end;

end.
