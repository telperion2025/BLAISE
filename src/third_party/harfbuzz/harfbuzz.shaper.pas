{ harfbuzz.shaper - what a script needs besides the rules that a font has for
  it. This is the shaper for scripts that need nothing, from which the others
  are made. After HarfBuzz d639197ed529's src/hb-ot-shape.hh, hb-ot-shaper.hh,
  hb-ot-shaper-default.cc and the plan of hb-ot-shape.cc, which Chromium 150
  has. Copyright 2009-2012 Red Hat, Inc., Google, Inc. and others. Pascal
  version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt.

  What is different here:
  - A shaper is an object that belongs to the plan and has the data that it
    needs, not a list of functions. }
unit harfbuzz.shaper;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map;

const
  { of marks that are put in order }
  kHbMaxCombiningMarks = 32;

type
  { what becomes of letters with accents }
  THbNormalization = (
    { nothing }
    kHbNoNormalization,
    kHbDecomposed,
    { one character as far as there is one, but only where marks are }
    kHbComposedDiacritics,
    { and everything else is taken apart first }
    kHbComposedDiacriticsNoShortCircuit);

  { when marks lose their width: never, before GPOS or after it }
  THbZeroWidthMarks = (kHbNoZeroWidthMarks, kHbZeroWidthEarly, kHbZeroWidthLate);

  { of the text From to To_ - 1, or of all of it }
  THbFeature = record
    Tag: THbTag;
    Value: LongWord;
    From, To_: LongWord;
  end;
  THbFeatures = TArray<THbFeature>;

  { what the text is, as far as the plan depends on it }
  THbSegmentProperties = record
    Direction: THbDirection;
    Script: THbScript;
    Language: RawByteString;
  end;

  THbShaper = class;
  THbShaperClass = class of THbShaper;

  { all that has to be done with a text of these properties in this face }
  THbShapePlan = class
  private
    { for whom it was made }
    FFace: THbFace;
    FProperties: THbSegmentProperties;
    FFeatures: THbFeatures;
    { the lookups in their order }
    FMap: THbMap;
    { what the script needs }
    FShaper: THbShaper;
  public
    { the bits of features that are used often }
    FracMask, NumrMask, DnomMask, RtlmMask, KernMask: LongWord;
    { what is to be done by the font and what without it }
    HasFrac, HasVert, HasGposMark, ZeroMarks, FallbackGlyphClasses, FallbackMarkPositioning,
      AdjustMarkPositioningWhenZeroing, ApplyGpos, ApplyKern: Boolean;
    constructor Create(Face: THbFace; const Properties: THbSegmentProperties; const Features: THbFeatures);
    destructor Destroy; override;
    { whether it is the one for these }
    function IsFor(const Properties: THbSegmentProperties; const Features: THbFeatures): Boolean;
    property Face: THbFace read FFace;
    property Properties: THbSegmentProperties read FProperties;
    property Features: THbFeatures read FFeatures;
    property Map: THbMap read FMap;
    property Shaper: THbShaper read FShaper;
  end;

  THbShaper = class
  private
    FPlan: THbShapePlan;
  protected
    { after GSUB doesn't need them any more }
    function ClearSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    property Plan: THbShapePlan read FPlan;
  public
    constructor Create(APlan: THbShapePlan); virtual;
    { the script's own features, and those that it doesn't want }
    procedure CollectFeatures(Builder: THbMapBuilder); virtual;
    procedure OverrideFeatures(Builder: THbMapBuilder); virtual;
    { once the map is there }
    procedure Prepare; virtual;
    procedure PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont); virtual;
    procedure PostprocessGlyphs(Buffer: THarfBuzzBuffer; Font: THbFont); virtual;
    function Decompose(AB: LongWord; out A, B: LongWord): Boolean; virtual;
    function Compose(A, B: LongWord; out AB: LongWord): Boolean; virtual;
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); virtual;
    procedure ReorderMarks(Buffer: THarfBuzzBuffer; Start, End_: LongInt); virtual;
    { if it is not 0, GPOS is only applied if the font has it for this script }
    class function GposTag: THbTag; virtual;
    class function Normalization: THbNormalization; virtual;
    class function ZeroWidthMarks: THbZeroWidthMarks; virtual;
    { kerning from the table kern, and marks placed by their shapes }
    class function FallbackPosition: Boolean; virtual;
  end;

{ for the caller: a feature for all of the text or for a part }
function HbFeature(Tag: THbTag; Value: LongWord; From: LongWord = 0; To_: LongWord = $FFFFFFFF): THbFeature;
function HbIsGlobal(const Feature: THbFeature): Boolean; inline;

implementation

uses harfbuzz.shaper_list, harfbuzz.kern;

function HbFeature(Tag: THbTag; Value: LongWord; From, To_: LongWord): THbFeature;
begin
  Result.Tag := Tag;
  Result.Value := Value;
  Result.From := From;
  Result.To_ := To_;
end;

{ for the whole text }
function HbIsGlobal(const Feature: THbFeature): Boolean;
begin
  Result := (Feature.From = 0) and (Feature.To_ = $FFFFFFFF);
end;

{ THbShapePlan }

procedure CollectFeatures(Builder: THbMapBuilder; const Properties: THbSegmentProperties; Shaper: THbShaper;
  const Features: THbFeatures);
var I: LongInt;
begin
  { before all others, as it goes with the settings of a variable font }
  Builder.EnableFeature(HbTag('rvrn'));
  Builder.AddGsubPause;
  case Properties.Direction of
    kHbLtr:
    begin
      Builder.EnableFeature(HbTag('ltra'));
      Builder.EnableFeature(HbTag('ltrm'));
    end;
    kHbRtl:
    begin
      Builder.EnableFeature(HbTag('rtla'));
      { only for characters that have no mirrored one, so it isn't on for all }
      Builder.AddFeature(HbTag('rtlm'));
    end;
  end;
  { off until a fraction is found }
  Builder.AddFeature(HbTag('frac'));
  Builder.AddFeature(HbTag('numr'));
  Builder.AddFeature(HbTag('dnom'));
  Builder.EnableFeature(HbTag('rand'), [kHbRandom], kHbMaxFeatureValue);
  { fonts for testing HarfBuzz have these }
  Builder.EnableFeature(HbTag('Harf'));
  Builder.EnableFeature(HbTag('HARF'));
  Shaper.CollectFeatures(Builder);
  Builder.EnableFeature(HbTag('Buzz'));
  Builder.EnableFeature(HbTag('BUZZ'));
  Builder.EnableFeature(HbTag('abvm'));
  Builder.EnableFeature(HbTag('blwm'));
  Builder.EnableFeature(HbTag('ccmp'));
  Builder.EnableFeature(HbTag('locl'));
  { a joiner between a letter and its mark doesn't matter to them }
  Builder.EnableFeature(HbTag('mark'), [kHbManualZwnj, kHbManualZwj]);
  Builder.EnableFeature(HbTag('mkmk'), [kHbManualZwnj, kHbManualZwj]);
  Builder.EnableFeature(HbTag('rlig'));
  { features that only make sense in a line }
  if HbIsHorizontal(Properties.Direction) then
  begin
    Builder.EnableFeature(HbTag('calt'));
    Builder.EnableFeature(HbTag('clig'));
    Builder.EnableFeature(HbTag('curs'));
    Builder.EnableFeature(HbTag('dist'));
    Builder.EnableFeature(HbTag('kern'), [kHbHasFallback]);
    Builder.EnableFeature(HbTag('liga'));
    Builder.EnableFeature(HbTag('rclt'));
  end
  else
    { Many fonts have it only for some script, but it is needed for all }
    Builder.EnableFeature(HbTag('vert'), [kHbGlobalSearch]);
  { what the caller wants comes later, so it wins }
  for I := 0 to High(Features) do
    if HbIsGlobal(Features[I]) then Builder.AddFeature(Features[I].Tag, [kHbGlobal], Features[I].Value)
    else Builder.AddFeature(Features[I].Tag, [], Features[I].Value);
  { what the script can't do without comes last }
  Shaper.OverrideFeatures(Builder);
end;

constructor THbShapePlan.Create(Face: THbFace; const Properties: THbSegmentProperties; const Features: THbFeatures);
var Builder: THbMapBuilder; KernTag: THbTag; Kern: THbKern; HasGpos, HasGposKern: Boolean;
begin
  FFace := Face;
  FProperties := Properties;
  FFeatures := Features;
  FMap := THbMap.Create;
  Builder := THbMapBuilder.Create(Face, Properties.Script, Properties.Language);
  try
    { the script that the font has decides, too, as some have an old and a new
      one }
    FShaper := HbShaperFor(Properties.Script, Properties.Direction, Builder.ChosenScript[kHbGsub]).Create(Self);
    CollectFeatures(Builder, Properties, FShaper, Features);
    Builder.Compile(FMap);
  finally
    Builder.Free;
  end;
  FracMask := FMap.OneMaskOf(HbTag('frac'));
  NumrMask := FMap.OneMaskOf(HbTag('numr'));
  DnomMask := FMap.OneMaskOf(HbTag('dnom'));
  { the font can make fractions, either as one or in parts }
  HasFrac := (FracMask <> 0) or ((NumrMask <> 0) and (DnomMask <> 0));
  RtlmMask := FMap.OneMaskOf(HbTag('rtlm'));
  HasVert := FMap.OneMaskOf(HbTag('vert')) <> 0;
  if HbIsHorizontal(Properties.Direction) then KernTag := HbTag('kern') else KernTag := HbTag('vkrn');
  KernMask := FMap.MaskOf(KernTag);
  HasGposKern := FMap.HasFeature(kHbGpos, KernTag);
  FallbackGlyphClasses := not Face.Gdef.HasGlyphClasses;
  { some scripts want none but their own rules }
  HasGpos := Face.Gpos.HasData and ((FShaper.GposTag = 0) or (FShaper.GposTag = FMap.ChosenScript[kHbGpos]));
  ApplyGpos := HasGpos;
  Kern := THbKern.Create(Face);
  try
    { the older table is for fonts that say nothing in the newer one }
    if not HasGposKern or not ApplyGpos then ApplyKern := Kern.HasData and FShaper.FallbackPosition;
    { a state machine needs the widths that are there }
    ZeroMarks := (FShaper.ZeroWidthMarks <> kHbNoZeroWidthMarks) and not (ApplyKern and Kern.HasStateMachine);
    HasGposMark := FMap.OneMaskOf(HbTag('mark')) <> 0;
    AdjustMarkPositioningWhenZeroing := not ApplyGpos and not (ApplyKern and Kern.HasCrossStream);
  finally
    Kern.Free;
  end;
  { nothing in the font moves the marks, so their shapes have to say it }
  FallbackMarkPositioning := AdjustMarkPositioningWhenZeroing and FShaper.FallbackPosition;
  { now the masks are known }
  FShaper.Prepare;
end;

{ the shaper belongs to the plan }
destructor THbShapePlan.Destroy;
begin
  FShaper.Free;
  FMap.Free;
  inherited;
end;

{ a plan can be used again for a text with the same properties }
function THbShapePlan.IsFor(const Properties: THbSegmentProperties; const Features: THbFeatures): Boolean;
var I: LongInt;
begin
  Result := (Properties.Direction = FProperties.Direction) and (Properties.Script = FProperties.Script) and
    (Properties.Language = FProperties.Language) and (Length(Features) = Length(FFeatures));
  { where a feature applies makes no difference, but whether that is everywhere does }
  if Result then
    for I := 0 to High(Features) do
      if (Features[I].Tag <> FFeatures[I].Tag) or (Features[I].Value <> FFeatures[I].Value) or
        (HbIsGlobal(Features[I]) <> HbIsGlobal(FFeatures[I])) then Exit(False);
end;

{ THbShaper }

constructor THbShaper.Create(APlan: THbShapePlan);
begin
  FPlan := APlan;
end;

function THbShaper.ClearSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
begin
  { it has a place of its own, so that nothing need be done }
  Result := False;
end;

{ all that follows is what most scripts do. Those with rules of their own change
  it }
procedure THbShaper.CollectFeatures(Builder: THbMapBuilder);
begin
end;

procedure THbShaper.OverrideFeatures(Builder: THbMapBuilder);
begin
end;

procedure THbShaper.Prepare;
begin
end;

procedure THbShaper.PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
end;

procedure THbShaper.PostprocessGlyphs(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
end;

{ as Unicode has it }
function THbShaper.Decompose(AB: LongWord; out A, B: LongWord): Boolean;
begin
  Result := HbDecompose(AB, A, B);
end;

function THbShaper.Compose(A, B: LongWord; out AB: LongWord): Boolean;
begin
  Result := HbCompose(A, B, AB);
end;

procedure THbShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
end;

procedure THbShaper.ReorderMarks(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
begin
end;

{ 0: any script will do in GPOS }
class function THbShaper.GposTag: THbTag;
begin
  Result := 0;
end;

{ letters with marks in one glyph, if there is one }
class function THbShaper.Normalization: THbNormalization;
begin
  Result := kHbComposedDiacritics;
end;

{ marks lose their width after GPOS }
class function THbShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbZeroWidthLate;
end;

class function THbShaper.FallbackPosition: Boolean;
begin
  Result := True;
end;

end.
