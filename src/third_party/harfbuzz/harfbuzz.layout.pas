{ harfbuzz.layout - what a font says about the glyphs that go together: the
  tables GDEF, GSUB and GPOS, as far as finding things in them. How they are
  applied is in harfbuzz.apply. After HarfBuzz d639197ed529's
  src/hb-ot-layout-common.hh, hb-ot-layout.hh, hb-ot-layout.cc,
  hb-ot-layout-gsubgpos.hh, OT/Layout/Common, OT/Layout/GDEF and hb-font.hh,
  which Chromium 150 has. Copyright 2007-2015 Red Hat, Inc., Google, Inc. and
  others. Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt.

  What is different here:
  - HarfBuzz checks a whole table first, and then reads it without looking.
    Here each number is looked for inside the table, and is 0 if it isn't.
  - An extension lookup is replaced by the one that it stands for as soon as a
    lookup is opened.
  - Tables for more than 64K glyphs are left out, as Chromium does.
  - The settings of a variable font are those of skrifa.font. HarfBuzz works
    them out itself, with numbers of another kind. Of the conditions for other
    features only the first kind is there, which asks for no more than the
    coordinates.
  - Nothing is remembered of where a glyph was found. What HarfBuzz remembers
    also lets it pass over a lookup without marking the glyphs that it looked at
    as unsafe to concatenate, so that there are sometimes more of these here.
    Chromium doesn't ask for that mark. }
unit harfbuzz.layout;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}

interface

uses skrifa.font_data, skrifa.variations, skrifa.font, harfbuzz.unicode, harfbuzz.buffer;

const
  { of a lookup }
  kHbRightToLeft = $0001;
  kHbIgnoreBaseGlyphs = $0002;
  kHbIgnoreLigatures = $0004;
  kHbIgnoreMarks = $0008;
  kHbIgnoreFlags = $000E;
  kHbUseMarkFilteringSet = $0010;
  kHbMarkAttachmentType = $FF00;

  kHbNotCovered = -1;
  { for a script, a language or a feature }
  kHbNotFound = -1;

type
  THbTableIndex = (kHbGsub, kHbGpos);

  { a list of glyphs }
  THbCoverage = record
    Data: TFontData;
    { where in the list it is, or kHbNotCovered }
    function IndexOf(Glyph: LongWord): LongInt;
    procedure Collect(var Digest: THbDigest);
  end;

  { a number for each glyph }
  THbClassDefinition = record
    Data: TFontData;
    function ClassOf(Glyph: LongWord): LongWord;
  end;

  { what a table does, and how it is written }
  THbSubtableKind = (kNoSubtable, kSingleSubst1, kSingleSubst2, kMultipleSubst, kAlternateSubst, kLigatureSubst,
    kReverseChainSubst, kContext1, kContext2, kContext3, kChainContext1, kChainContext2, kChainContext3, kSinglePos1,
    kSinglePos2, kPairPos1, kPairPos2, kCursivePos, kMarkBasePos, kMarkLigPos, kMarkMarkPos);

  { a part of a lookup, with the glyphs that it can begin with }
  THbSubtable = record
    Kind: THbSubtableKind;
    Data: TFontData;
    Coverage: THbCoverage;
    Digest: THbDigest;
  end;
  PHbSubtable = ^THbSubtable;

  { one step: a list of tables, of which the first that fits is used }
  THbLookup = class
  public
    { its flags, and above them the number of its set of marks }
    Props: LongWord;
    { from the end of the text to its start }
    IsReverse: Boolean;
    Subtables: array of THbSubtable;
    Digest: THbDigest;
    constructor Create(const Data: TFontData; Table: THbTableIndex);
  end;

  { GSUB or GPOS }
  THbLayoutTable = class
  private
    FData, FScripts, FFeatures, FLookupList, FVariations: TFontData;
    FTable: THbTableIndex;
    { made when they are first needed }
    FLookups: array of THbLookup;
    function FindScript(Tag: THbTag): LongInt;
    function LanguageSystem(Script, Language: LongInt): TFontData;
    function GetLookupCount: LongInt;
    function GetHasData: Boolean;
  public
    { only reads the list of what there is }
    constructor Create(const Data: TFontData; Table: THbTableIndex);
    destructor Destroy; override;
    { nil: there is none }
    function Lookup(Index: LongInt): THbLookup;
    { the first of Tags that there is; False if only a default was found }
    function SelectScript(const Tags: array of THbTag; out Script: LongInt; out Chosen: THbTag): Boolean;
    function SelectLanguage(Script: LongInt; const Tags: array of THbTag): LongInt;
    { kHbNotFound: none }
    function RequiredFeature(Script, Language: LongInt): LongInt;
    function LanguageFeatures(Script, Language: LongInt): TArray<LongInt>;
    function FeatureCount: LongInt;
    function FeatureTag(Feature: LongInt): THbTag;
    function FindFeature(Tag: THbTag): LongInt;
    { which of the changes to features there is for a variable font with these coordinates, or kHbNotFound }
    function FindVariation(const Coordinates: array of SmallInt): LongInt;
    function FeatureLookups(Feature, Variation: LongInt): TArray<LongInt>;
    property LookupCount: LongInt read GetLookupCount;
    property HasData: Boolean read GetHasData;
  end;

  { GDEF: what each glyph is }
  THbGdef = class
  private
    FData, FMarkSets: TFontData;
    FGlyphClasses, FMarkClasses: THbClassDefinition;
    { sets of marks that a lookup may name }
    FMarkSetCount: LongInt;
    FHasGlyphClasses: Boolean;
    FVariationStore: TItemVariationStore;
  public
    { the other two are only for their length }
    constructor Create(const Data, Gsub, Gpos: TFontData);
    { kHbBaseGlyph, kHbLigature or kHbMark, with the class of the mark }
    function GlyphProps(Glyph: LongWord): Word;
    function MarkSetCovers(MarkSet: LongInt; Glyph: LongWord): Boolean;
    function CheckLookupProps(Props: LongWord): LongWord;
    property HasGlyphClasses: Boolean read FHasGlyphClasses;
    { how much the places of glyphs change in a variable font }
    property VariationStore: TItemVariationStore read FVariationStore;
  end;

  { a font file, for all sizes }
  THbFace = class
  private
    FFont: TSkrifaFont;
    FGdef: THbGdef;
    { GSUB and GPOS }
    FTables: array[THbTableIndex] of THbLayoutTable;
    FUnitsPerEm: LongInt;
    function GetTable(Index: THbTableIndex): THbLayoutTable;
    function GetGsub: THbLayoutTable;
    function GetGpos: THbLayoutTable;
  public
    { the plans that HbShape has made for it, the last one used first }
    Plans: TArray<TObject>;
    { it does not own Font }
    constructor Create(Font: TSkrifaFont);
    destructor Destroy; override;
    property Font: TSkrifaFont read FFont;
    property Gdef: THbGdef read FGdef;
    property Table[Index: THbTableIndex]: THbLayoutTable read GetTable;
    property Gsub: THbLayoutTable read GetGsub;
    property Gpos: THbLayoutTable read GetGpos;
    property UnitsPerEm: LongInt read FUnitsPerEm;
  end;

  { how large a glyph is, and where it begins }
  THbGlyphExtents = record
    XBearing, YBearing, Width, Height: LongInt;
  end;

  { A face in a size. The virtual methods are what the font file says; whoever
    draws the text may know better }
  THbFont = class
  private
    FFace: THbFace;
    FXScale, FYScale: LongInt;
    FXMult, FYMult: Int64;
    FXMultF, FYMultF: Single;
  public
    constructor Create(Face: THbFace);
    { how much an em is }
    procedure SetScale(X, Y: LongInt);
    function EmScaleX(V: LongInt): LongInt; inline;
    function EmScaleY(V: LongInt): LongInt; inline;
    { for what has a fraction: to the nearest, and halves away from 0 }
    function EmScaleFX(V: Single): LongInt;
    function EmScaleFY(V: Single): LongInt;
    function EmFScaleX(V: LongInt): Single; inline;
    function EmFScaleY(V: LongInt): Single; inline;
    { what to add for the settings of a variable font; Device is what the font says of that }
    function DeviceDeltaX(const Device: TFontData): LongInt;
    function DeviceDeltaY(const Device: TFontData): LongInt;
    { it has settings, and not only its own defaults }
    function IsVaried: Boolean; inline;

    function NominalGlyph(C: LongWord; out Glyph: LongWord): Boolean; virtual;
    function VariationGlyph(C, Selector: LongWord; out Glyph: LongWord): Boolean; virtual;
    function GlyphHAdvance(Glyph: LongWord): LongInt; virtual;
    function GlyphVAdvance(Glyph: LongWord): LongInt; virtual;
    function GlyphVOrigin(Glyph: LongWord; out X, Y: LongInt): Boolean; virtual;
    function GlyphExtents(Glyph: LongWord; out Extents: THbGlyphExtents): Boolean; virtual;
    { above and below the line, both up }
    function HExtents(out Ascender, Descender: LongInt): Boolean; virtual;

    function HasGlyph(C: LongWord): Boolean;
    { of the direction the text is written in }
    procedure AdvanceForDirection(Glyph: LongWord; Direction: THbDirection; out X, Y: LongInt);
    { from the origin for horizontal text to that for Direction }
    procedure OriginForDirection(Glyph: LongWord; Direction: THbDirection; out X, Y: LongInt);
    property Face: THbFace read FFace;
    property XScale: LongInt read FXScale;
    property YScale: LongInt read FYScale;
  end;

{ to the nearest, and halves up }
function HbRound(X: Single): LongInt; inline;
{ what the I-th 16-bit offset in the list at Offset leads to; before the list is its length }
function HbOffsetInList(const Data: TFontData; Offset, I: SizeInt): TFontData; inline;

implementation

uses Math, skrifa.outline;

function HbRound(X: Single): LongInt;
var S: Single;
begin
  S := X + 0.5;
  { down, so that a half goes up below 0 as well }
  Result := Floor(S);
end;

function HbOffsetInList(const Data: TFontData; Offset, I: SizeInt): TFontData;
begin
  if (I < 0) or (I >= Data.U16(Offset)) then Result := TFontData.Create(nil, 0)
  else Result := Data.At16(Offset + 2 + I * 2);
end;

{ THbCoverage }

function THbCoverage.IndexOf(Glyph: LongWord): LongInt;
var Lo, Hi, M: LongInt; G: LongWord;
begin
  Lo := 0;
  Hi := LongInt(Data.U16(2)) - 1;
  case Data.U16(0) of
    { a list of glyphs }
    1:
      while Lo <= Hi do
      begin
        { it is in order, so it is halved again and again }
        M := (Lo + Hi) shr 1;
        G := Data.U16(4 + M * 2);
        if Glyph < G then Hi := M - 1
        else if Glyph > G then Lo := M + 1
        else Exit(M);
      end;
    { a list of ranges, each with the number of its first glyph }
    2:
      while Lo <= Hi do
      begin
        { halved again and again }
        M := (Lo + Hi) shr 1;
        G := Data.U16(4 + M * 6);
        if Glyph < G then Hi := M - 1
        else if Glyph > Data.U16(6 + M * 6) then Lo := M + 1
        { the place in the range, and what was before it }
        else Exit(LongInt(Data.U16(8 + M * 6)) + LongInt(Glyph - G));
      end;
  end;
  Result := kHbNotCovered;
end;

{ adds all glyphs to the digest }
procedure THbCoverage.Collect(var Digest: THbDigest);
var I, First, Last: LongInt;
begin
  case Data.U16(0) of
    { glyph by glyph }
    1:
      for I := 0 to LongInt(Data.U16(2)) - 1 do Digest.Add(Data.U16(4 + I * 2));
    2:
      { range by range }
      for I := 0 to LongInt(Data.U16(2)) - 1 do
      begin
        First := Data.U16(4 + I * 6);
        Last := Data.U16(6 + I * 6);
        if First <= Last then Digest.AddRange(First, Last);
      end;
  end;
end;

{ THbClassDefinition }

function THbClassDefinition.ClassOf(Glyph: LongWord): LongWord;
var Lo, Hi, M: LongInt; G: LongWord;
begin
  case Data.U16(0) of
    { one number for each glyph of a single range }
    1:
    begin
      G := Data.U16(2);
      if (Glyph >= G) and (Glyph - G < Data.U16(4)) then Exit(Data.U16(6 + (Glyph - G) * 2));
    end;
    { a list of ranges, in order }
    2:
    begin
      Lo := 0;
      Hi := LongInt(Data.U16(2)) - 1;
      while Lo <= Hi do
      begin
        { the same for classes }
        M := (Lo + Hi) shr 1;
        if Glyph < Data.U16(4 + M * 6) then Hi := M - 1
        else if Glyph > Data.U16(6 + M * 6) then Lo := M + 1
        else Exit(Data.U16(8 + M * 6));
      end;
    end;
  end;
  { glyphs that are not named have class 0 }
  Result := 0;
end;

{ THbLookup }

function SubtableKind(Table: THbTableIndex; LookupType, Format: Word): THbSubtableKind;
begin
  Result := kNoSubtable;
  if Table = kHbGpos then
    { the types for contexts have other numbers }
    case LookupType of
      { GPOS }
      1:
        case Format of
          1: Exit(kSinglePos1);
          2: Exit(kSinglePos2);
        end;
      2:
        case Format of
          1: Exit(kPairPos1);
          2: Exit(kPairPos2);
        end;
      3: if Format = 1 then Exit(kCursivePos);
      4: if Format = 1 then Exit(kMarkBasePos);
      5: if Format = 1 then Exit(kMarkLigPos);
      6: if Format = 1 then Exit(kMarkMarkPos);
      { a context in GPOS is number 7, and in GSUB number 5 }
      7: LookupType := 5;
      8: LookupType := 6;
    else
      Exit;
    end
  else
    { GSUB }
    case LookupType of
      1:
        case Format of
          1: Exit(kSingleSubst1);
          2: Exit(kSingleSubst2);
        end;
      2: if Format = 1 then Exit(kMultipleSubst);
      3: if Format = 1 then Exit(kAlternateSubst);
      4: if Format = 1 then Exit(kLigatureSubst);
      8: if Format = 1 then Exit(kReverseChainSubst);
    end;
  { the contexts are the same in both tables }
  case LookupType of
    5:
      case Format of
        1: Result := kContext1;
        2: Result := kContext2;
        3: Result := kContext3;
      end;
    6:
      case Format of
        1: Result := kChainContext1;
        2: Result := kChainContext2;
        3: Result := kChainContext3;
      end;
  end;
end;

{ a table that can't be read becomes one that does nothing }
constructor THbLookup.Create(const Data: TFontData; Table: THbTableIndex);
const kExtension: array[THbTableIndex] of Word = (7, 9);
var I, Count, Position: LongInt; LookupType, SubType: Word; Sub: TFontData;
begin
  { the flags say what is passed over }
  LookupType := Data.U16(0);
  Props := Data.U16(2);
  Count := Data.U16(4);
  { the number of the set follows the subtables }
  if Props and kHbUseMarkFilteringSet <> 0 then Inc(Props, LongWord(Data.U16(6 + Count * 2)) shl 16);
  SetLength(Subtables, Count);
  for I := 0 to Count - 1 do
  begin
    Sub := Data.At16(6 + I * 2);
    SubType := LookupType;
    { it only says where the real one is, as that may be further away }
    if SubType = kExtension[Table] then
    begin
      if Sub.U16(0) = 1 then SubType := Sub.U16(2) else SubType := 0;
      Sub := Sub.At32(4);
      { one that leads to another such one is not allowed }
      if SubType = kExtension[Table] then SubType := 0;
    end;
    { the first subtable decides for all }
    if (I = 0) and (Table = kHbGsub) then IsReverse := SubType = 8;
    Subtables[I].Kind := SubtableKind(Table, SubType, Sub.U16(0));
    Subtables[I].Data := Sub;
    { all kinds but two have it at the same place }
    Position := 2;
    case Subtables[I].Kind of
      kContext3: Position := 6;
      kChainContext3: Position := 6 + Sub.U16(2) * 2;
    end;
    Subtables[I].Coverage.Data := Sub.At16(Position);
    Subtables[I].Digest.Clear;
    { what isn't in here needn't be looked for in the subtable }
    if Subtables[I].Kind <> kNoSubtable then Subtables[I].Coverage.Collect(Subtables[I].Digest);
    Digest.AddDigest(Subtables[I].Digest);
  end;
end;

{ THbLayoutTable }

constructor THbLayoutTable.Create(const Data: TFontData; Table: THbTableIndex);
begin
  FTable := Table;
  FData := Data;
  { another version isn't known }
  if Data.U16(0) = 1 then
  begin
    FScripts := Data.At16(4);
    FFeatures := Data.At16(6);
    FLookupList := Data.At16(8);
    { newer ones have changes for variable fonts }
    if Data.U16(2) >= 1 then FVariations := Data.At32(10);
  end;
  { only the places for the lookups. They are read later }
  SetLength(FLookups, FLookupList.U16(0));
end;

destructor THbLayoutTable.Destroy;
var L: THbLookup;
begin
  for L in FLookups do L.Free;
  inherited;
end;

{ the version is never 0 }
function THbLayoutTable.GetHasData: Boolean;
begin
  Result := FData.U32(0) <> 0;
end;

function THbLayoutTable.GetLookupCount: LongInt;
begin
  Result := Length(FLookups);
end;

{ nil for a number that the font doesn't have }
function THbLayoutTable.Lookup(Index: LongInt): THbLookup;
begin
  if (Index < 0) or (Index >= Length(FLookups)) then Exit(nil);
  { only read once it is needed }
  if FLookups[Index] = nil then FLookups[Index] := THbLookup.Create(HbOffsetInList(FLookupList, 0, Index), FTable);
  Result := FLookups[Index];
end;

{ in a sorted list of tags, each with an offset }
function FindTag(const Data: TFontData; Offset: LongInt; Tag: THbTag): LongInt;
var Lo, Hi, M: LongInt; T: THbTag;
begin
  { halved again and again }
  Lo := 0;
  Hi := LongInt(Data.U16(Offset)) - 1;
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    T := Data.U32(Offset + 2 + M * 6);
    if Tag < T then Hi := M - 1
    else if Tag > T then Lo := M + 1
    else Exit(M);
  end;
  Result := kHbNotFound;
end;

{ the place of a script in the list }
function THbLayoutTable.FindScript(Tag: THbTag): LongInt;
begin
  Result := FindTag(FScripts, 0, Tag);
end;

{ the first of the tags that the font has }
function THbLayoutTable.SelectScript(const Tags: array of THbTag; out Script: LongInt; out Chosen: THbTag): Boolean;
const kDefaults: array[0..2] of THbTag = ($44464C54 { DFLT }, $64666C74 { dflt }, $6C61746E { latn });
var Tag: THbTag;
begin
  { the tags in the order in which they are wanted }
  for Tag in Tags do
  begin
    Script := FindScript(Tag);
    Chosen := Tag;
    if Script <> kHbNotFound then Exit(True);
  end;
  { what fonts have for all other scripts }
  for Tag in kDefaults do
  begin
    Script := FindScript(Tag);
    Chosen := Tag;
    if Script <> kHbNotFound then Exit(False);
  end;
  Chosen := 0;
  Result := False;
end;

function ScriptData(const Scripts: TFontData; Script: LongInt): TFontData;
begin
  { there is none }
  if (Script < 0) or (Script >= Scripts.U16(0)) then Result := TFontData.Create(nil, 0)
  else Result := Scripts.At16(2 + Script * 6 + 4);
end;

{ kHbNotFound is the script's default }
function THbLayoutTable.SelectLanguage(Script: LongInt; const Tags: array of THbTag): LongInt;
var Data: TFontData; Tag: THbTag;
begin
  Data := ScriptData(FScripts, Script);
  { the languages in the order in which they are wanted }
  for Tag in Tags do
  begin
    Result := FindTag(Data, 2, Tag);
    if Result <> kHbNotFound then Exit;
  end;
  Result := FindTag(Data, 2, $64666C74 { dflt });
end;

function THbLayoutTable.LanguageSystem(Script, Language: LongInt): TFontData;
begin
  Result := ScriptData(FScripts, Script);
  { what the script has for all other languages }
  if Language = kHbNotFound then Result := Result.At16(0)
  else if Language < Result.U16(2) then Result := Result.At16(4 + Language * 6 + 4)
  else Result := TFontData.Create(nil, 0);
end;

function THbLayoutTable.RequiredFeature(Script, Language: LongInt): LongInt;
var Data: TFontData;
begin
  Data := LanguageSystem(Script, Language);
  if not Data.Has(0, 6) then Exit(kHbNotFound);
  Result := Data.U16(2);
  { the number that means none }
  if Result = $FFFF then Result := kHbNotFound;
end;

{ the features that a language has }
function THbLayoutTable.LanguageFeatures(Script, Language: LongInt): TArray<LongInt>;
var Data: TFontData; I: LongInt;
begin
  Data := LanguageSystem(Script, Language);
  Result := nil;
  SetLength(Result, Data.U16(4));
  { their numbers in the list of features }
  for I := 0 to High(Result) do Result[I] := Data.U16(6 + I * 2);
end;

function THbLayoutTable.FeatureCount: LongInt;
begin
  Result := FFeatures.U16(0);
end;

{ four letters, such as liga }
function THbLayoutTable.FeatureTag(Feature: LongInt): THbTag;
begin
  if (Feature < 0) or (Feature >= FeatureCount) then Result := 0 else Result := FFeatures.U32(2 + Feature * 6);
end;

{ in the order of the list, where one tag may come more than once }
function THbLayoutTable.FindFeature(Tag: THbTag): LongInt;
var I: LongInt;
begin
  for I := 0 to FeatureCount - 1 do
    if FeatureTag(I) = Tag then Exit(I);
  Result := kHbNotFound;
end;

{ for example another form of the dollar sign for heavy weights }
function THbLayoutTable.FindVariation(const Coordinates: array of SmallInt): LongInt;
var Conditions: TFontData;

  { a range of one axis }
  function IsMet(const Condition: TFontData): Boolean;
  var Axis, Coordinate: LongInt;
  begin
    { another kind of condition isn't known }
    if Condition.U16(0) <> 1 then Exit(False);
    Axis := Condition.U16(2);
    { an axis that isn't there stays at its default }
    if Axis < Length(Coordinates) then Coordinate := Coordinates[Axis] else Coordinate := 0;
    Result := (Condition.I16(4) <= Coordinate) and (Coordinate <= Condition.I16(6));
  end;

var I, J: LongInt; AllMet: Boolean;
begin
  { the first one of which all conditions are met }
  for I := 0 to FVariations.I32(4) - 1 do
  begin
    { the table ends too soon }
    if not FVariations.Has(8 + SizeInt(I) * 8, 8) then Break;
    Conditions := FVariations.At32(8 + SizeInt(I) * 8);
    AllMet := True;
    { every condition of the set }
    for J := 0 to LongInt(Conditions.U16(0)) - 1 do AllMet := AllMet and IsMet(Conditions.At32(2 + J * 4));
    if AllMet then Exit(I);
  end;
  Result := kHbNotFound;
end;

function THbLayoutTable.FeatureLookups(Feature, Variation: LongInt): TArray<LongInt>;
var Data, Changes: TFontData; I: LongInt;
begin
  Result := nil;
  if (Feature < 0) or (Feature >= FeatureCount) then Exit;
  { the feature itself }
  Data := FFeatures.At16(2 + Feature * 6 + 4);
  { with these settings the feature may have other lookups }
  if Variation <> kHbNotFound then
  begin
    Changes := FVariations.At32(8 + SizeInt(Variation) * 8 + 4);
    for I := 0 to LongInt(Changes.U16(4)) - 1 do
      if Changes.U16(6 + I * 6) = Feature then
      begin
        Data := Changes.At32(8 + I * 6);
        Break;
      end;
  end;
  { and its lookups }
  SetLength(Result, Data.U16(2));
  for I := 0 to High(Result) do Result[I] := Data.U16(4 + I * 2);
end;

{ THbGdef }

{ Old versions of some of Microsoft's and Apple's fonts call their letters
  marks there: Times New Roman, Tahoma, Himalaya, Cambria, Lucida Grande ... }
function IsBlocklisted(Gdef, Gsub, Gpos: LongInt): Boolean;
const
  { the lengths of GDEF, GSUB and GPOS, by which the bad files are known }
  kLengths: array[0..39, 0..2] of LongInt = (
    (442, 2874, 42038), (430, 2874, 40662), (442, 2874, 39116), (430, 2874, 39374), (490, 3046, 41638),
    (478, 3046, 41902), (898, 12554, 46470), (910, 12566, 47732), (928, 23298, 59332), (940, 23310, 60732),
    (964, 23836, 60072), (976, 23832, 61456), (994, 24474, 60336), (1006, 24470, 61740), (1006, 24576, 61346),
    (1018, 24572, 62828), (1006, 24576, 61352), (1018, 24572, 62834), (832, 7324, 47162), (844, 7302, 45474),
    (180, 13054, 7254), (192, 12638, 7254), (192, 12690, 7254), (188, 248, 3852), (188, 264, 3426),
    (1058, 47032, 11818), (1046, 47030, 12600), (1058, 71796, 16770), (1046, 71790, 17862), (1046, 71788, 17112),
    (1058, 71794, 17514), (1330, 109904, 57938), (1330, 109904, 58972), (1004, 59092, 14836), (588, 5078, 14418),
    (588, 5078, 14238), (894, 17162, 33960), (894, 17154, 34472), (816, 7868, 17052), (816, 7868, 17138));
var I: LongInt;
begin
  { all three lengths have to be the same }
  for I := 0 to High(kLengths) do
    if (kLengths[I, 0] = Gdef) and (kLengths[I, 1] = Gsub) and (kLengths[I, 2] = Gpos) then Exit(True);
  Result := False;
end;

constructor THbGdef.Create(const Data, Gsub, Gpos: TFontData);
begin
  if (Data.U16(0) <> 1) or IsBlocklisted(Data.Size, Gsub.Size, Gpos.Size) then Exit;
  FData := Data;
  { without it the kinds of glyphs have to be guessed }
  FHasGlyphClasses := Data.U16(4) <> 0;
  FGlyphClasses.Data := Data.At16(4);
  FMarkClasses.Data := Data.At16(10);
  { newer versions have more }
  if Data.U16(2) >= 2 then FMarkSets := Data.At16(12);
  if Data.U16(2) >= 3 then FVariationStore.Data := Data.At32(14);
  if FMarkSets.U16(0) = 1 then FMarkSetCount := FMarkSets.U16(2);
end;

function THbGdef.GlyphProps(Glyph: LongWord): Word;
begin
  case FGlyphClasses.ClassOf(Glyph) of
    1: Result := kHbBaseGlyph;
    2: Result := kHbLigature;
    { the class of the mark is in the upper byte }
    3: Result := kHbMark or FMarkClasses.ClassOf(Glyph) shl 8;
  else
    Result := 0;
  end;
end;

{ a set is a coverage }
function THbGdef.MarkSetCovers(MarkSet: LongInt; Glyph: LongWord): Boolean;
var Coverage: THbCoverage;
begin
  { a number that the font doesn't have }
  if MarkSet >= FMarkSetCount then Exit(False);
  Coverage.Data := FMarkSets.At32(4 + MarkSet * 4);
  Result := Coverage.IndexOf(Glyph) <> kHbNotCovered;
end;

{ without classes a lookup can't pass over anything }
function THbGdef.CheckLookupProps(Props: LongWord): LongWord;
begin
  Result := Props;
  { it names a set that the font doesn't have, so it is as if it named none }
  if (Props and kHbUseMarkFilteringSet <> 0) and (LongInt(Props shr 16) >= FMarkSetCount) then
    Result := Props and not LongWord(kHbUseMarkFilteringSet);
end;

{ THbFace }

constructor THbFace.Create(Font: TSkrifaFont);
var Gsub, Gpos: TFontData;
begin
  FFont := Font;
  Gsub := Font.Table('GSUB');
  Gpos := Font.Table('GPOS');
  FGdef := THbGdef.Create(Font.Table('GDEF'), Gsub, Gpos);
  FTables[kHbGsub] := THbLayoutTable.Create(Gsub, kHbGsub);
  FTables[kHbGpos] := THbLayoutTable.Create(Gpos, kHbGpos);
  FUnitsPerEm := Font.UnitsPerEm;
  { a size that can't be right }
  if (FUnitsPerEm < 16) or (FUnitsPerEm > 16384) then FUnitsPerEm := 1000;
end;

{ the plans for texts belong to the face as well }
destructor THbFace.Destroy;
var Plan: TObject;
begin
  for Plan in Plans do Plan.Free;
  FGdef.Free;
  FTables[kHbGsub].Free;
  FTables[kHbGpos].Free;
  inherited;
end;

{ the tables are always there, if only empty }
function THbFace.GetTable(Index: THbTableIndex): THbLayoutTable;
begin
  Result := FTables[Index];
end;

function THbFace.GetGsub: THbLayoutTable;
begin
  Result := FTables[kHbGsub];
end;

function THbFace.GetGpos: THbLayoutTable;
begin
  Result := FTables[kHbGpos];
end;

{ THbFont }

constructor THbFont.Create(Face: THbFace);
begin
  FFace := Face;
  { one to one, until something else is asked for }
  SetScale(Face.UnitsPerEm, Face.UnitsPerEm);
end;

procedure THbFont.SetScale(X, Y: LongInt);
var Scale: Single;
begin
  FXScale := X;
  FYScale := Y;
  { with no more digits than a Single has }
  Scale := Int64(X) * 65536;
  Scale := Scale / FFace.UnitsPerEm;
  { parts of 65536, so that no fraction is needed later }
  FXMult := Trunc(Scale);
  Scale := Int64(Y) * 65536;
  Scale := Scale / FFace.UnitsPerEm;
  { the same as fractions, for shapes }
  FYMult := Trunc(Scale);
  FXMultF := X / FFace.UnitsPerEm;
  FYMultF := Y / FFace.UnitsPerEm;
end;

{ half of a unit is added, so that it is rounded }
function THbFont.EmScaleX(V: LongInt): LongInt;
begin
  Result := SarInt64(V * FXMult + 32768, 16);
end;

function THbFont.EmScaleY(V: LongInt): LongInt;
begin
  Result := SarInt64(V * FYMult + 32768, 16);
end;

function RoundAway(S: Single): LongInt; inline;
begin
  { halves go away from 0 on both sides }
  if S < 0 then Result := Ceil(S - 0.5) else Result := Floor(S + 0.5);
end;

{ with fractions, for variable fonts }
function THbFont.EmScaleFX(V: Single): LongInt;
begin
  Result := RoundAway(V * FXMultF);
end;

function THbFont.EmScaleFY(V: Single): LongInt;
begin
  Result := RoundAway(V * FYMultF);
end;

{ a font without settings needs no deltas }
function THbFont.IsVaried: Boolean;
begin
  Result := FFace.Font.Coords <> nil;
end;

{ in units of the font. The other formats of Device are for sizes in whole pixels, which there are none of here }
function DeltaOf(Face: THbFace; const Device: TFontData): Single;
const kVariationIndex = $8000;
begin
  if (Face.Font.Coords = nil) or (Device.U16(4) <> kVariationIndex) then Exit(0);
  Result := Face.Gdef.VariationStore.SingleDelta(Device.U16(0), Device.U16(2), Face.Font.Coords);
end;

{ across }
function THbFont.DeviceDeltaX(const Device: TFontData): LongInt;
begin
  Result := EmScaleFX(DeltaOf(FFace, Device));
end;

{ up }
function THbFont.DeviceDeltaY(const Device: TFontData): LongInt;
begin
  Result := EmScaleFY(DeltaOf(FFace, Device));
end;

{ without rounding }
function THbFont.EmFScaleX(V: LongInt): Single;
begin
  Result := V * FXMultF;
end;

function THbFont.EmFScaleY(V: LongInt): Single;
begin
  Result := V * FYMultF;
end;

{ the glyph of a character }
function THbFont.NominalGlyph(C: LongWord; out Glyph: LongWord): Boolean;
begin
  Glyph := FFace.Font.GlyphOf(C);
  Result := Glyph <> 0;
end;

{ with a sign after it that asks for another form }
function THbFont.VariationGlyph(C, Selector: LongWord; out Glyph: LongWord): Boolean;
begin
  case FFace.Font.GlyphOfVariant(C, Selector, Glyph) of
    kUseDefault: begin
      { from the font itself: NominalGlyph may look for a selector of its own }
      Glyph := FFace.Font.GlyphOf(C);
      Result := Glyph <> 0;
    end;
    { a glyph of its own }
    kVariantGlyph: Result := True;
  { the font says nothing about it }
  else
    Glyph := 0;
    Result := False;
  end;
end;

{ how far the pen goes on }
function THbFont.GlyphHAdvance(Glyph: LongWord): LongInt;
begin
  Result := EmScaleX(FFace.Font.VariedAdvanceOf(Glyph));
end;

{ how high a line is }
function THbFont.HExtents(out Ascender, Descender: LongInt): Boolean;
var M: TSkrifaMetrics;
begin
  M := FFace.Font.Metrics(FFace.Font.UnitsPerEm);
  Ascender := EmScaleFY(M.Ascent);
  Descender := EmScaleFY(M.Descent);
  { False if the font doesn't say }
  Result := (M.Ascent <> 0) or (M.Descent <> 0);
end;

{ no vertical metrics are read yet: OpenTypeVerticalData does that for Blink }
function THbFont.GlyphVAdvance(Glyph: LongWord): LongInt;
var Ascender, Descender: LongInt;
begin
  if HExtents(Ascender, Descender) then Result := -(Ascender - Descender) else Result := -FYScale;
end;

function THbFont.GlyphVOrigin(Glyph: LongWord; out X, Y: LongInt): Boolean;
var Ascender, Descender: LongInt; Extents: THbGlyphExtents;
begin
  { the middle of its width }
  X := GlyphHAdvance(Glyph) div 2;
  if not HExtents(Ascender, Descender) then
  begin
    { usual parts of an em, as the font says nothing }
    Ascender := Trunc(FYScale * 0.8);
    Descender := Ascender - FYScale;
  end;
  if GlyphExtents(Glyph, Extents) then
    { in the middle of the line }
    Y := Extents.YBearing + SarLongint(Ascender - Descender - -Extents.Height, 1)
  else
    Y := Ascender;
  Result := True;
end;

function THbFont.GlyphExtents(Glyph: LongWord; out Extents: THbGlyphExtents): Boolean;
var Path: TGlyphPath; I: LongInt; XMin, YMin, XMax, YMax: Single;
begin
  Extents := Default(THbGlyphExtents);
  Result := GlyphOutline(FFace.Font, Glyph, FFace.UnitsPerEm, Path);
  { there is nothing to see }
  if not Result or (Path.PointCount = 0) then Exit;
  XMin := Path.Points[0].X;
  XMax := XMin;
  YMin := -Path.Points[0].Y;
  YMax := YMin;
  { its y goes down }
  for I := 1 to Path.PointCount - 1 do
  begin
    XMin := Min(XMin, Path.Points[I].X);
    XMax := Max(XMax, Path.Points[I].X);
    YMin := Min(YMin, -Path.Points[I].Y);
    YMax := Max(YMax, -Path.Points[I].Y);
  end;
  { whole numbers around all of it }
  Extents.XBearing := EmScaleX(Floor(XMin));
  Extents.YBearing := EmScaleY(Ceil(YMax));
  Extents.Width := EmScaleX(Ceil(XMax)) - Extents.XBearing;
  { below 0, as it goes down }
  Extents.Height := EmScaleY(Floor(YMin)) - Extents.YBearing;
end;

{ can the font show it }
function THbFont.HasGlyph(C: LongWord): Boolean;
var Glyph: LongWord;
begin
  Result := NominalGlyph(C, Glyph);
end;

{ only one of the two is not 0 }
procedure THbFont.AdvanceForDirection(Glyph: LongWord; Direction: THbDirection; out X, Y: LongInt);
begin
  X := 0;
  Y := 0;
  if HbIsHorizontal(Direction) then X := GlyphHAdvance(Glyph) else Y := GlyphVAdvance(Glyph);
end;

{ glyphs hang from the middle of their top in vertical text }
procedure THbFont.OriginForDirection(Glyph: LongWord; Direction: THbDirection; out X, Y: LongInt);
begin
  X := 0;
  Y := 0;
  if HbIsVertical(Direction) then GlyphVOrigin(Glyph, X, Y);
end;

end.
