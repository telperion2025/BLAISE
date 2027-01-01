{ harfbuzz.shaper_indic - nine scripts of India: puts the parts of a syllable in
  the order that fonts expect, once before and once after they have made their
  half letters and joined ones. After HarfBuzz d639197ed529's
  src/hb-ot-shaper-indic.cc, which Chromium 150 has. Copyright 2011-2012 Google,
  Inc. Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt. }
unit harfbuzz.shaper_indic;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper, harfbuzz.shaper_syllabic,
  harfbuzz.shaper_indic_table;

type
  { where the sign for an r before the letter ends up }
  THbRephPosition = (kRephAfterMain = kPosAfterMain, kRephBeforeSub = kPosBeforeSub, kRephAfterSub = kPosAfterSub,
    kRephBeforePost = kPosBeforePost, kRephAfterPost = kPosAfterPost);
  THbRephMode = (
    { ra and halant at the start become one }
    kRephImplicit,
    { only with a joiner after them }
    kRephExplicit,
    { it has a character of its own }
    kRephIsLetter);

  { how the scripts differ }
  THbIndicConfig = record
    Script: THbScript;
    { fonts may be made for a specification older than the one with names that end in 2 }
    HasOldSpec: Boolean;
    Virama: LongWord;
    RephPosition: THbRephPosition;
    RephMode: THbRephMode;
    { forms below the letter are also made of what is before the letter }
    BelowFormsBeforeBase: Boolean;
  end;

  THbIndicShaper = class(THbSyllabicShaper)
  private type
    { those that are only for a part of a syllable }
    TFeature = (kRphf, kPref, kBlwf, kAbvf, kHalf, kPstf, kInit);
  private
    FConfig: THbIndicConfig;
    FIsOldSpec, FHasViramaGlyph: Boolean;
    { 0: the font has none }
    FViramaGlyph: LongWord;
    { the lookups that say what a consonant does in this font }
    FRphf, FPref, FBlwf, FPstf, FVatu: THbFeatureLookups;
    { the bits of the features that only a part of the syllable gets }
    FMasks: array[TFeature] of LongWord;
    function SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { the order that the rules of the font expect }
    function InitialReordering(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { the order in which it is shown }
    function FinalReordering(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { whether it goes below or behind the main letter }
    function ConsonantPosition(Consonant: LongWord): Byte;
    procedure UpdateConsonantPositions(Font: THbFont; Buffer: THarfBuzzBuffer);
    { the main letter of a syllable }
    function FindBase(Info: PHbGlyphInfo; Start, End_: LongInt; out HasReph: Boolean): LongInt;
    procedure AssignPositions(Buffer: THarfBuzzBuffer; Start, End_, Base: LongInt; HasReph: Boolean);
    { by the positions, and says where the base is now }
    function SortSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt): LongInt;
    { which part gets which features }
    procedure ApplyMasks(Buffer: THarfBuzzBuffer; Start, End_, Base: LongInt);
    procedure ReorderInitially(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
    { the base can be another one after the substitutions }
    function FindFinalBase(Buffer: THarfBuzzBuffer; Start, End_: LongInt; var TryPref: Boolean): LongInt;
    { vowels that are shown on the left }
    procedure MoveLeftVowels(Buffer: THarfBuzzBuffer; Start, End_: LongInt; var Base: LongInt);
    { the small r that goes above }
    procedure MoveReph(Buffer: THarfBuzzBuffer; Start, End_: LongInt; var Base: LongInt);
    { a letter that goes to the front }
    procedure MovePref(Buffer: THarfBuzzBuffer; Start, End_: LongInt; Base: LongInt);
    procedure ReorderFinally(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
  public
    { what the thread of work is: the features in their order }
    procedure CollectFeatures(Builder: THbMapBuilder); override;
    procedure OverrideFeatures(Builder: THbMapBuilder); override;
    procedure Prepare; override;
    procedure PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    function Decompose(AB: LongWord; out A, B: LongWord): Boolean; override;
    function Compose(A, B: LongWord; out AB: LongWord): Boolean; override;
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    class function ZeroWidthMarks: THbZeroWidthMarks; override;
  end;

implementation

uses icu.uchar;

const
  { scripts that need something special }
  kDevanagari = $44657661;
  kKannada = $4B6E6461;
  kMalayalam = $4D6C796D;
  kTamil = $54616D6C;

  { where the reph goes, and how it is written, for each script }
  kConfigs: array[0..9] of THbIndicConfig = (
    (Script: kHbInvalidScript; HasOldSpec: False; Virama: 0; RephPosition: kRephBeforePost; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    (Script: kDevanagari; HasOldSpec: True; Virama: $094D; RephPosition: kRephBeforePost; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    { Bengali }
    (Script: $42656E67; HasOldSpec: True; Virama: $09CD; RephPosition: kRephAfterSub; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    { Gurmukhi }
    (Script: $47757275; HasOldSpec: True; Virama: $0A4D; RephPosition: kRephBeforeSub; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    { Gujarati }
    (Script: $47756A72; HasOldSpec: True; Virama: $0ACD; RephPosition: kRephBeforePost; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    { Oriya }
    (Script: $4F727961; HasOldSpec: True; Virama: $0B4D; RephPosition: kRephAfterMain; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    (Script: kTamil; HasOldSpec: True; Virama: $0BCD; RephPosition: kRephAfterPost; RephMode: kRephImplicit;
      BelowFormsBeforeBase: True),
    { Telugu }
    (Script: $54656C75; HasOldSpec: True; Virama: $0C4D; RephPosition: kRephAfterPost; RephMode: kRephExplicit;
      BelowFormsBeforeBase: False),
    (Script: kKannada; HasOldSpec: True; Virama: $0CCD; RephPosition: kRephAfterPost; RephMode: kRephImplicit;
      BelowFormsBeforeBase: False),
    (Script: kMalayalam; HasOldSpec: True; Virama: $0D4D; RephPosition: kRephAfterMain; RephMode: kRephIsLetter;
      BelowFormsBeforeBase: True));

  { one after another, between the two reorderings }
  kBasicFeatures: array[0..10] of string[4] = ('nukt', 'akhn', 'rphf', 'rkrf', 'pref', 'blwf', 'abvf', 'half', 'pstf',
    'vatu', 'cjct');
  { all at once after them }
  kOtherFeatures: array[0..5] of string[4] = ('init', 'pres', 'abvs', 'blws', 'psts', 'haln');
  kPartFeatures: array[0..6] of string[4] = ('rphf', 'pref', 'blwf', 'abvf', 'half', 'pstf', 'init');

  kConsonants = [kOtC, kOtCS, kOtRa, kOtCM, kOtV, kOtPLACEHOLDER, kOtDOTTEDCIRCLE];
  kJoiners = [kOtZWJ, kOtZWNJ];
  { vowel signs }
  kMatras = [kOtM, kOtMPst];
  { after which a vowel is not at the start of a word }
  kWordCategories = [TCharCategory.FormatChar, TCharCategory.Unassigned, TCharCategory.PrivateUseChar,
    TCharCategory.Surrogate, TCharCategory.LowercaseLetter, TCharCategory.ModifierLetter, TCharCategory.OtherLetter,
    TCharCategory.TitlecaseLetter, TCharCategory.UppercaseLetter, TCharCategory.CombiningSpacingMark,
    TCharCategory.EnclosingMark, TCharCategory.NonSpacingMark];

type
  TCategorySet = set of 0..63;

{ ShaperCategory is what a glyph is, and ShaperAuxiliary where in the syllable it goes }
function IsOneOf(const Info: THbGlyphInfo; const Categories: TCategorySet): Boolean; inline;
begin
  Result := (Info.ShaperCategory in Categories) and not Info.Ligated;
end;

{ one that can be the main letter }
function IsConsonant(const Info: THbGlyphInfo): Boolean; inline;
begin
  Result := IsOneOf(Info, kConsonants);
end;

{ the two joiners }
function IsJoiner(const Info: THbGlyphInfo): Boolean; inline;
begin
  Result := IsOneOf(Info, kJoiners);
end;

{ the sign that takes the vowel away }
function IsHalant(const Info: THbGlyphInfo): Boolean; inline;
begin
  Result := IsOneOf(Info, [kOtH]);
end;

{ the plan }

procedure THbIndicShaper.CollectFeatures(Builder: THbMapBuilder);

  procedure Add(const Name: AnsiString);
  var Flags: THbFeatureFlags; Part: LongInt;
  begin
    Flags := kHbManualJoiners + [kHbPerSyllable, kHbGlobal];
    { what is for a part of the syllable only is off until that is known }
    for Part := 0 to High(kPartFeatures) do
      if kPartFeatures[Part] = Name then Exclude(Flags, kHbGlobal);
    Builder.AddFeature(HbTag(Name), Flags);
  end;

var I: LongInt;
begin
  { syllables are found first }
  Builder.AddGsubPause(SetupSyllables);
  Builder.EnableFeature(HbTag('locl'), [kHbPerSyllable]);
  Builder.EnableFeature(HbTag('ccmp'), [kHbPerSyllable]);
  { then all is put in order for the font }
  Builder.AddGsubPause(InitialReordering);
  { these go one after the other }
  for I := 0 to High(kBasicFeatures) do
  begin
    Add(kBasicFeatures[I]);
    { each one sees what the one before it has made }
    Builder.AddGsubPause;
  end;
  Builder.AddGsubPause(FinalReordering);
  for I := 0 to High(kOtherFeatures) do Add(kOtherFeatures[I]);
end;

procedure THbIndicShaper.OverrideFeatures(Builder: THbMapBuilder);
begin
  { it would join letters that have to stay apart }
  Builder.DisableFeature(HbTag('liga'));
  Builder.AddGsubPause;
end;

procedure THbIndicShaper.Prepare;
var I: LongInt; F: TFeature; ZeroContext: Boolean;
begin
  FConfig := kConfigs[0];
  for I := 1 to High(kConfigs) do
    if kConfigs[I].Script = Plan.Properties.Script then FConfig := kConfigs[I];
  { the new tags are the old ones with a 2 at the end }
  FIsOldSpec := FConfig.HasOldSpec and (Plan.Map.ChosenScript[kHbGsub] and $FF <> Ord('2'));
  { found out by trying what Windows does }
  ZeroContext := not FIsOldSpec and (Plan.Properties.Script <> kMalayalam);
  FRphf.Init(Plan.Map, HbTag('rphf'), ZeroContext);
  FPref.Init(Plan.Map, HbTag('pref'), ZeroContext);
  FBlwf.Init(Plan.Map, HbTag('blwf'), ZeroContext);
  FPstf.Init(Plan.Map, HbTag('pstf'), ZeroContext);
  FVatu.Init(Plan.Map, HbTag('vatu'), ZeroContext);
  for F := Low(F) to High(F) do FMasks[F] := Plan.Map.OneMaskOf(HbTag(kPartFeatures[Ord(F)]));
end;

{ the text }

procedure THbIndicShaper.PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
  HbApplyVowelConstraints(Buffer);
end;

function THbIndicShaper.Decompose(AB: LongWord; out A, B: LongWord): Boolean;
begin
  case AB of
    { letters with a dot that count as letters: rra, rra and rha of Bengali, and au of Tamil }
    $0931, $09DC, $09DD, $0B94: Result := False;
  else
    Result := HbDecompose(AB, A, B);
  end;
end;

function THbIndicShaper.Compose(A, B: LongWord; out AB: LongWord): Boolean;
begin
  { yya, which Unicode doesn't put together }
  if (A = $09AF) and (B = $09BC) then
  begin
    AB := $09DF;
    Exit(True);
  end;
  Result := inherited Compose(A, B, AB);
end;

{ what each character is, from the table }
procedure THbIndicShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do
    HbIndicPropertiesOf(Buffer.Info[I].Codepoint, Buffer.Info[I].ShaperCategory, Buffer.Info[I].ShaperAuxiliary);
end;

{ cuts the text into syllables }
function THbIndicShaper.SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  { which letters belong together }
  HbFindSyllables(Buffer, HbIndicMachine);
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    { a line may not end within a syllable }
    Buffer.UnsafeToBreak(Start, End_);
    Start := End_;
  end;
  Result := False;
end;

{ before the basic features }

{ where a letter goes that follows another one, by the forms that the font has for it. Virama and letter are tried in
  both orders, because some fonts for the new specification have rules for the old one }
function THbIndicShaper.ConsonantPosition(Consonant: LongWord): Byte;
var Face: THbFace;

  function Would(const Lookups: THbFeatureLookups): Boolean;
  begin
    Result := Lookups.WouldSubstitute(Face, [FViramaGlyph, Consonant]) or
      Lookups.WouldSubstitute(Face, [Consonant, FViramaGlyph]);
  end;

begin
  { a form below, a form behind, or none }
  Face := Plan.Face;
  if Would(FBlwf) or Would(FVatu) then Result := kPosBelowC
  else if Would(FPstf) or Would(FPref) then Result := kPosPostC
  else Result := kPosBaseC;
end;

{ the table has only a guess for this }
procedure THbIndicShaper.UpdateConsonantPositions(Font: THbFont; Buffer: THarfBuzzBuffer);
var I: LongInt;
begin
  { the sign is looked up once }
  if not FHasViramaGlyph then
  begin
    { only asked for once }
    if (FConfig.Virama = 0) or not Font.NominalGlyph(FConfig.Virama, FViramaGlyph) then FViramaGlyph := 0;
    FHasViramaGlyph := True;
  end;
  { without a halant no letter has another form }
  if FViramaGlyph = 0 then Exit;
  for I := 0 to Buffer.Len - 1 do
    if Buffer.Info[I].ShaperAuxiliary = kPosBaseC then
      Buffer.Info[I].ShaperAuxiliary := ConsonantPosition(Buffer.Info[I].Codepoint);
end;

{ The base is the last letter that has no form below or behind another one, or the first letter. A ra that becomes a
  reph is not the base if there is another letter }
function THbIndicShaper.FindBase(Info: PHbGlyphInfo; Start, End_: LongInt; out HasReph: Boolean): LongInt;
var Limit, I: LongInt; SeenBelow: Boolean;
begin
  Result := End_;
  HasReph := False;
  Limit := Start;
  { ra and halant at the start, and the font can make a reph of them }
  if (FMasks[kRphf] <> 0) and (Start + 3 <= End_) and (((FConfig.RephMode = kRephImplicit) and
    not IsJoiner(Info[Start + 2])) or ((FConfig.RephMode = kRephExplicit) and
    (Info[Start + 2].ShaperCategory = kOtZWJ))) then
  begin
    HasReph := FRphf.WouldSubstitute(Plan.Face, [Info[Start].Codepoint, Info[Start + 1].Codepoint]) or
      ((FConfig.RephMode = kRephExplicit) and FRphf.WouldSubstitute(Plan.Face, [Info[Start].Codepoint,
      Info[Start + 1].Codepoint, Info[Start + 2].Codepoint]));
    if HasReph then Inc(Limit, 2);
  end
  { the reph is a character already }
  else if (FConfig.RephMode = kRephIsLetter) and (Info[Start].ShaperCategory = kOtRepha) then
  begin
    HasReph := True;
    Inc(Limit);
  end;
  if HasReph then
  begin
    { joiners belong to it }
    while (Limit < End_) and IsJoiner(Info[Limit]) do Inc(Limit);
    Result := Start;
  end;

  { backwards from the end }
  I := End_;
  SeenBelow := False;
  repeat
    Dec(I);
    if IsConsonant(Info[I]) then
    begin
      Result := I;
      { a letter with no such form, or one behind that has another below it }
      if (Info[I].ShaperAuxiliary <> kPosBelowC) and ((Info[I].ShaperAuxiliary <> kPosPostC) or SeenBelow) then Break;
      if Info[I].ShaperAuxiliary = kPosBelowC then SeenBelow := True;
    end
    { halant and a joiner ask for a half form }
    else if (Start < I) and (Info[I].ShaperCategory = kOtZWJ) and (Info[I - 1].ShaperCategory = kOtH) then Break;
  until I <= Limit;
  { nothing but the reph is there, so it is an ordinary letter }
  if HasReph and (Result = Start) and (Limit - Result <= 2) then HasReph := False;
end;

procedure THbIndicShaper.AssignPositions(Buffer: THarfBuzzBuffer; Start, End_, Base: LongInt; HasReph: Boolean);
var I, J, Last: LongInt; Info: PHbGlyphInfo; LastPosition: Byte; NoDoubleHalants: Boolean;
begin
  Info := Buffer.Info;
  { all before the base goes to its left }
  for I := Start to Base - 1 do
    if Info[I].ShaperAuxiliary > kPosPreC then Info[I].ShaperAuxiliary := kPosPreC;
  if Base < End_ then Info[Base].ShaperAuxiliary := kPosBaseC;
  if HasReph then Info[Start].ShaperAuxiliary := kPosRaToBecomeReph;

  { by the old specification the first halant after the base goes behind the last letter, but in Kannada not if there
    is one already }
  if FIsOldSpec then
  begin
    { Kannada must not get two of them }
    NoDoubleHalants := Buffer.Script = kKannada;
    for I := Base + 1 to End_ - 1 do
      if Info[I].ShaperCategory = kOtH then
      begin
        { the last consonant }
        J := End_ - 1;
        while (J > I) and not IsConsonant(Info[J]) and not (NoDoubleHalants and (Info[J].ShaperCategory = kOtH)) do
          Dec(J);
        if (J > I) and (Info[J].ShaperCategory <> kOtH) then HbMoveGlyph(Info, I, J);
        Break;
      end;
  end;

  { dots, halants and joiners go with what is before them }
  LastPosition := kPosStart;
  for I := Start to End_ - 1 do
    if Info[I].ShaperCategory in kJoiners + [kOtN, kOtRS, kOtCM, kOtH] then
    begin
      Info[I].ShaperAuxiliary := LastPosition;
      if (Info[I].ShaperCategory = kOtH) and (LastPosition = kPosPreM) then
        { but a halant doesn't go to the left with a vowel }
        for J := I - 1 downto Start do
          if Info[J].ShaperAuxiliary <> kPosPreM then
          begin
            Info[I].ShaperAuxiliary := Info[J].ShaperAuxiliary;
            Break;
          end;
    end
    else if Info[I].ShaperAuxiliary <> kPosSmvd then
    begin
      { a sign before such a vowel goes where the vowel goes }
      if (Info[I].ShaperCategory = kOtMPst) and (I > Start) and (Info[I - 1].ShaperCategory = kOtSM) then
        Info[I - 1].ShaperAuxiliary := Info[I].ShaperAuxiliary;
      LastPosition := Info[I].ShaperAuxiliary;
    end;

  { and letters after the base take with them what is before them }
  Last := Base;
  for I := Base + 1 to End_ - 1 do
    if IsConsonant(Info[I]) then
    begin
      for J := Last + 1 to I - 1 do
        if Info[J].ShaperAuxiliary < kPosSmvd then Info[J].ShaperAuxiliary := Info[I].ShaperAuxiliary;
      Last := I;
    end
    else if Info[I].ShaperCategory in kMatras then Last := I;
end;

{ by their positions; the result is where the base is now }
function THbIndicShaper.SortSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt): LongInt;
const kDone = 255;
var
  I, J, Next, First, Least, Greatest, FirstLeft, LastLeft: LongInt; Info: PHbGlyphInfo; Syllable: Byte; T: THbGlyphInfo;
begin
  Info := Buffer.Info;
  { in the meantime Syllable is where a glyph was }
  Syllable := Info[Start].Syllable;
  { where each one was, as they are sorted next }
  for I := Start to End_ - 1 do Info[I].Syllable := (I - Start) and $FF;
  for I := Start + 1 to End_ - 1 do
  begin
    T := Info[I];
    J := I;
    { those with the same position stay in their order }
    while (J > Start) and (Info[J - 1].ShaperAuxiliary > T.ShaperAuxiliary) do
    begin
      Info[J] := Info[J - 1];
      Dec(J);
    end;
    Info[J] := T;
  end;

  FirstLeft := End_;
  LastLeft := End_;
  Result := End_;
  for I := Start to End_ - 1 do
    { the base, and the vowels that go to its left }
    if Info[I].ShaperAuxiliary = kPosBaseC then
    begin
      Result := I;
      Break;
    end
    else if Info[I].ShaperAuxiliary = kPosPreM then
    begin
      if FirstLeft = End_ then FirstLeft := I;
      LastLeft := I;
    end;
  { several vowels on the left are in the other order, but each keeps its dots after it }
  if FirstLeft < LastLeft then
  begin
    Buffer.ReverseRange(FirstLeft, LastLeft + 1);
    First := FirstLeft;
    for I := FirstLeft to LastLeft do
      { each vowel with its dots is turned round once more }
      if Info[I].ShaperCategory in kMatras then
      begin
        Buffer.ReverseRange(First, I + 1);
        First := I + 1;
      end;
  end;

  { What changed places is one cluster, but only from the base on: what is before it moves again later }
  if FIsOldSpec or (End_ - Start > 127) then Buffer.MergeClusters(Result, End_)
  else
    for I := Result to End_ - 1 do
      { follow the places from one to the next, until it comes back to the
        first }
      if Info[I].Syllable <> kDone then
      begin
        { those that have changed places }
        Least := I;
        Greatest := I;
        J := Start + Info[I].Syllable;
        { follows it to where it came from }
        while J <> I do
        begin
          if J < Least then Least := J;
          if J > Greatest then Greatest := J;
          Next := Start + Info[J].Syllable;
          Info[J].Syllable := kDone;
          J := Next;
        end;
        if Least < Result then Least := Result;
        { all that has moved is one cluster }
        Buffer.MergeClusters(Least, Greatest + 1);
      end;
  { the number was used for something else in between }
  for I := Start to End_ - 1 do Info[I].Syllable := Syllable;
end;

{ the parts before the base, the base, and those after it }
procedure THbIndicShaper.ApplyMasks(Buffer: THarfBuzzBuffer; Start, End_, Base: LongInt);
var I, J: LongInt; Mask: LongWord; Info: PHbGlyphInfo;
begin
  Info := Buffer.Info;
  I := Start;
  { only the reph itself }
  while (I < End_) and (Info[I].ShaperAuxiliary = kPosRaToBecomeReph) do
  begin
    Info[I].Mask := Info[I].Mask or FMasks[kRphf];
    Inc(I);
  end;
  { what is before the base becomes half letters }
  Mask := FMasks[kHalf];
  if not FIsOldSpec and FConfig.BelowFormsBeforeBase then Mask := Mask or FMasks[kBlwf];
  for I := Start to Base - 1 do Info[I].Mask := Info[I].Mask or Mask;
  { what is after it goes below, above or behind }
  Mask := FMasks[kBlwf] or FMasks[kAbvf] or FMasks[kPstf];
  for I := Base + 1 to End_ - 1 do Info[I].Mask := Info[I].Mask or Mask;

  { in old fonts for Devanagari ra has its form below the letter before the base, too }
  if FIsOldSpec and (Buffer.Script = kDevanagari) then
    for I := Start to Base - 2 do
      if (Info[I].ShaperCategory = kOtRa) and (Info[I + 1].ShaperCategory = kOtH) and
        ((I + 2 = Base) or (Info[I + 2].ShaperCategory <> kOtZWJ)) then
        for J := I to I + 1 do Info[J].Mask := Info[J].Mask or FMasks[kBlwf];

  { a ra that goes before the base }
  if (FMasks[kPref] <> 0) and (Base + 2 < End_) then
    for I := Base + 1 to End_ - 2 do
      if FPref.WouldSubstitute(Plan.Face, [Info[I].Codepoint, Info[I + 1].Codepoint]) then
      begin
        for J := I to I + 1 do Info[J].Mask := Info[J].Mask or FMasks[kPref];
        Break;
      end;

  { a non-joiner forbids half forms. That it is there is enough to forbid joined letters, as it isn't passed over }
  for I := Start + 1 to End_ - 1 do
    { joiners say how the writer wants it }
    if IsJoiner(Info[I]) and (Info[I].ShaperCategory = kOtZWNJ) then
    begin
      J := I;
      { all up to the consonant before it }
      repeat
        Dec(J);
        Info[J].Mask := Info[J].Mask and not FMasks[kHalf];
      until (J <= Start) or IsConsonant(Info[J]);
    end;
end;

{ one syllable, before the font's rules }
procedure THbIndicShaper.ReorderInitially(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var Base: LongInt; Info: PHbGlyphInfo; HasReph: Boolean;
begin
  { only for real syllables }
  if not (Buffer.Info[Start].Syllable and $F in [kIndicVowelSyllable, kIndicConsonantSyllable, kIndicBrokenCluster,
    kIndicStandaloneCluster]) then Exit;
  Info := Buffer.Info;
  { in Kannada ra, halant and joiner mean ra, joiner and halant, as people used to write them }
  if (Buffer.Script = kKannada) and (Start + 3 <= End_) and IsOneOf(Info[Start], [kOtRa]) and
    IsHalant(Info[Start + 1]) and IsOneOf(Info[Start + 2], [kOtZWJ]) then
  begin
    Buffer.MergeClusters(Start + 1, Start + 3);
    HbMoveGlyph(Info, Start + 1, Start + 2);
  end;
  Base := FindBase(Info, Start, End_, HasReph);
  { each gets a place }
  AssignPositions(Buffer, Start, End_, Base, HasReph);
  { and goes there }
  Base := SortSyllable(Buffer, Start, End_);
  ApplyMasks(Buffer, Start, End_, Base);
end;

{ for all syllables }
function THbIndicShaper.InitialReordering(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  UpdateConsonantPositions(Font, Buffer);
  { a syllable without a letter gets a circle to stand on }
  Result := HbInsertDottedCircles(Font, Buffer, kIndicBrokenCluster, kOtDOTTEDCIRCLE, kOtRepha, kPosEnd);
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    ReorderInitially(Buffer, Start, End_);
    Start := End_;
  end;
end;

{ after the basic features }

function THbIndicShaper.FindFinalBase(Buffer: THarfBuzzBuffer; Start, End_: LongInt; var TryPref: Boolean): LongInt;
var I: LongInt; Info: PHbGlyphInfo;
begin
  Info := Buffer.Info;
  Result := Start;
  { the first one that isn't left of the base }
  while (Result < End_) and (Info[Result].ShaperAuxiliary < kPosBaseC) do Inc(Result);
  if Result < End_ then
  begin
    if TryPref then
      for I := Result + 1 to End_ - 1 do
        if Info[I].Mask and FMasks[kPref] <> 0 then
        begin
          if not Info[I].Substituted or not Info[I].LigatedAndDidntMultiply then
          begin
            { the font didn't make it, so it is an ordinary letter and the base }
            Result := I;
            while (Result < End_) and IsHalant(Info[Result]) do Inc(Result);
            if Result < End_ then Info[Result].ShaperAuxiliary := kPosBaseC;
            TryPref := False;
          end;
          Break;
        end;
    if Result < End_ then
    begin
      { in Malayalam letters under the base that weren't made either }
      if Buffer.Script = kMalayalam then
      begin
        I := Result + 1;
        while I < End_ do
        begin
          { on over halants and their joiners }
          while (I < End_) and IsJoiner(Info[I]) do Inc(I);
          if (I = End_) or not IsHalant(Info[I]) then Break;
          Inc(I);
          { over the joiners again }
          while (I < End_) and IsJoiner(Info[I]) do Inc(I);
          if (I < End_) and IsConsonant(Info[I]) and (Info[I].ShaperAuxiliary = kPosBelowC) then
          begin
            { it goes on as the base }
            Result := I;
            Info[Result].ShaperAuxiliary := kPosBaseC;
          end;
          Inc(I);
        end;
      end;
      { it was made into something behind the base, so the base is before it }
      if (Start < Result) and (Info[Result].ShaperAuxiliary > kPosBaseC) then Dec(Result);
    end;
  end;
  { a joiner alone is no base }
  if (Result = End_) and (Start < Result) and IsOneOf(Info[Result - 1], [kOtZWJ]) then Dec(Result);
  if Result < End_ then
    { a dot or a halant is no base either }
    while (Start < Result) and IsOneOf(Info[Result], [kOtN, kOtH]) do Dec(Result);
end;

{ from the start of the syllable to the last half letter, that is, behind the last halant that can still be seen }
procedure THbIndicShaper.MoveLeftVowels(Buffer: THarfBuzzBuffer; Start, End_: LongInt; var Base: LongInt);
var NewPos, I, ClusterEnd: LongInt; Info: PHbGlyphInfo;
begin
  { there is nothing before the base }
  if (Start + 1 >= End_) or (Start >= Base) then Exit;
  Info := Buffer.Info;
  NewPos := Base - 1;
  if Base = End_ then Dec(NewPos);
  { Malayalam and Tamil have no half letters, and there it goes right before the base }
  if (Buffer.Script <> kMalayalam) and (Buffer.Script <> kTamil) then
    repeat
      while (NewPos > Start) and not IsOneOf(Info[NewPos], kMatras + [kOtH]) do Dec(NewPos);
      { there is no halant, so the vowel stays at the start }
      if not IsHalant(Info[NewPos]) or (Info[NewPos].ShaperAuxiliary = kPosPreM) then
      begin
        NewPos := Start;
        Break;
      end;
      { with a joiner after it, it is as if there were no halant }
      if (NewPos + 1 >= End_) or (Info[NewPos + 1].ShaperCategory <> kOtZWJ) or (NewPos <= Start) then Break;
      Dec(NewPos);
    until False;
  if (Start < NewPos) and (Info[NewPos].ShaperAuxiliary <> kPosPreM) then
  begin
    for I := NewPos - 1 downto Start do
      if Info[I].ShaperAuxiliary = kPosPreM then
      begin
        { the base moves one to the left }
        if (I < Base) and (Base <= NewPos) then Dec(Base);
        HbMoveGlyph(Info, I, NewPos);
        ClusterEnd := Base + 1;
        if ClusterEnd > End_ then ClusterEnd := End_;
        { they changed places, so they are one cluster }
        Buffer.MergeClusters(NewPos, ClusterEnd);
        Dec(NewPos);
      end;
  end
  else
    { it stays where it is, but still belongs to the base }
    for I := Start to Base - 1 do
      if Info[I].ShaperAuxiliary = kPosPreM then
      begin
        ClusterEnd := Base + 1;
        if ClusterEnd > End_ then ClusterEnd := End_;
        Buffer.MergeClusters(I, ClusterEnd);
        Break;
      end;
end;

{ the reph was put at the start; now it goes where the script has it }
procedure THbIndicShaper.MoveReph(Buffer: THarfBuzzBuffer; Start, End_: LongInt; var Base: LongInt);
var Info: PHbGlyphInfo;

  { False: after the letters }
  function FindPosition(out Position: LongInt): Boolean;
  begin
    { behind the first halant between the reph and the base, and a joiner after it }
    Position := Start + 1;
    while (Position < Base) and not IsHalant(Info[Position]) do Inc(Position);
    { there is one }
    if Position < Base then
    begin
      if (Position + 1 < Base) and IsJoiner(Info[Position + 1]) then Inc(Position);
      Exit(True);
    end;
    Position := Base;
    case FConfig.RephPosition of
      { other scripts put it behind the base or the letters below }
      kRephAfterMain:
        while (Position + 1 < End_) and (Info[Position + 1].ShaperAuxiliary <= kPosAfterMain) do Inc(Position);
      kRephAfterSub:
        while (Position + 1 < End_) and not (Info[Position + 1].ShaperAuxiliary in [kPosPostC, kPosAfterPost,
          kPosSmvd]) do Inc(Position);
    { it is looked for in another way }
    else
      Exit(False);
    end;
    Result := Position < End_;
  end;

{ where the reph goes }
var Position, I: LongInt;
begin
  Info := Buffer.Info;
  { a reph that is a letter must not have been changed, and others must have been made }
  if (Start + 1 >= End_) or (Info[Start].ShaperAuxiliary <> kPosRaToBecomeReph) or
    ((Info[Start].ShaperCategory = kOtRepha) = Info[Start].LigatedAndDidntMultiply) then Exit;
  if not FindPosition(Position) then
  begin
    { the end, but before the signs that belong to the syllable }
    Position := End_ - 1;
    while (Position > Start) and (Info[Position].ShaperAuxiliary = kPosSmvd) do Dec(Position);
    { and before a halant after a vowel, as Uniscribe does it }
    if IsHalant(Info[Position]) then
    begin
      { the base may have vowels behind it, and the halant follows one of them }
      I := Base + 1;
      while I < Position do
      begin
        if Info[I].ShaperCategory in kMatras then Dec(Position);
        Inc(I);
      end;
    end;
  end;
  { all that it moves past is one cluster with it }
  Buffer.MergeClusters(Start, Position + 1);
  HbMoveGlyph(Info, Start, Position);
  { the base moves one to the left }
  if (Start < Base) and (Base <= Position) then Dec(Base);
end;

{ a ra that goes before the base, if the font has made its form }
procedure THbIndicShaper.MovePref(Buffer: THarfBuzzBuffer; Start, End_: LongInt; Base: LongInt);
var I, NewPos: LongInt; Info: PHbGlyphInfo;
begin
  Info := Buffer.Info;
  for I := Base + 1 to End_ - 1 do
    if Info[I].Mask and FMasks[kPref] <> 0 then
    begin
      { the font didn't make it, so it stays where it is }
      if not Info[I].LigatedAndDidntMultiply then Exit;
      { as with vowels on the left }
      NewPos := Base;
      if (Buffer.Script <> kMalayalam) and (Buffer.Script <> kTamil) then
        while (NewPos > Start) and not IsOneOf(Info[NewPos - 1], kMatras + [kOtH]) do Dec(NewPos);
      { after a halant the joiner stays with it }
      if (NewPos > Start) and IsHalant(Info[NewPos - 1]) and (NewPos < End_) and IsJoiner(Info[NewPos]) then
        Inc(NewPos);
      Buffer.MergeClusters(NewPos, I + 1);
      HbMoveGlyph(Info, I, NewPos);
      Exit;
    end;
end;

procedure THbIndicShaper.ReorderFinally(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var I, Base: LongInt; Info: PHbGlyphInfo; TryPref: Boolean;
begin
  Info := Buffer.Info;
  { a halant that went into a ligature and came out again }
  if FViramaGlyph <> 0 then
    for I := Start to End_ - 1 do
      if (Info[I].Codepoint = FViramaGlyph) and Info[I].Ligated and Info[I].Multiplied then
      begin
        Info[I].ShaperCategory := kOtH;
        Info[I].ClearLigatedAndMultiplied;
      end;
  { once more, as glyphs have changed }
  TryPref := FMasks[kPref] <> 0;
  Base := FindFinalBase(Buffer, Start, End_, TryPref);
  { the vowels to the left }
  MoveLeftVowels(Buffer, Start, End_, Base);
  MoveReph(Buffer, Start, End_, Base);
  { and the letter that goes to the front }
  if TryPref then MovePref(Buffer, Start, End_, Base);
  { a vowel on the left at the start of a word }
  if Info[Start].ShaperAuxiliary = kPosPreM then
    { there is a form for that, but only if no letter is before it }
    if (Start = 0) or not (TCharCategory(Info[Start - 1].Category) in kWordCategories) then
      Info[Start].Mask := Info[Start].Mask or FMasks[kInit]
    else Buffer.UnsafeToBreak(Start - 1, Start + 1);
end;

{ for all syllables }
function THbIndicShaper.FinalReordering(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    ReorderFinally(Buffer, Start, End_);
    Start := End_;
  end;
  Result := False;
end;

{ the marks have their widths from the font }
class function THbIndicShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbNoZeroWidthMarks;
end;

end.
