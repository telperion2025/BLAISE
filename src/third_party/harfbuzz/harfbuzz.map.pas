{ harfbuzz.map - which lookups of a font a text needs, in which order, and which
  of its glyphs each is for. After HarfBuzz d639197ed529's src/hb-ot-map.hh,
  hb-ot-map.cc and a part of hb-ot-layout.cc, which Chromium 150 has. Copyright
  2009-2013 Red Hat, Inc., Google, Inc. and others. Pascal version copyright (c)
  2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt. }
unit harfbuzz.map;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout;

const
  kHbMaxFeatureValue = 255;

type
  THbTagPair = array[THbTableIndex] of THbTag;
  THbNumberPair = array[THbTableIndex] of LongInt;
  THbFlagPair = array[THbTableIndex] of Boolean;

  THbFeatureFlag = (
    { for the whole text }
    kHbGlobal,
    { the shaper does something if the font doesn't have it }
    kHbHasFallback,
    { joiners are not passed over }
    kHbManualZwnj, kHbManualZwj,
    { if the language doesn't have it, that of any other will do }
    kHbGlobalSearch,
    { 255 is any of the alternates }
    kHbRandom,
    { it doesn't go beyond a syllable }
    kHbPerSyllable);
  THbFeatureFlags = set of THbFeatureFlag;

  { it may change the text between two stages; True: other glyphs are there }
  THbPauseFunction = function(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean of object;

  { a lookup, and the glyphs that it is for }
  THbLookupMap = record
    Index: Word;
    AutoZwnj, AutoZwj, Random, PerSyllable: Boolean;
    Mask: LongWord;
  end;

  { which lookups are needed for a text, and in which order }
  THbMap = class
  private type
    { a feature, with its bits in the masks }
    TFeature = record
      Tag: THbTag;
      Index, Stage: THbNumberPair;
      Shift: Byte;
      Mask, OneMask: LongWord;
      NeedsFallback, AutoZwnj, AutoZwj, Random, PerSyllable: Boolean;
    end;
    { up to where the lookups of a stage go }
    TStage = record
      { the first lookup that isn't in it }
      LastLookup: LongInt;
      Pause: THbPauseFunction;
    end;
  private
    FFeatures: array of TFeature;
    FLookups: array[THbTableIndex] of array of THbLookupMap;
    FStages: array[THbTableIndex] of array of TStage;
    function Find(Tag: THbTag): LongInt;
  public
    ChosenScript: THbTagPair;
    FoundScript: THbFlagPair;
    { of every glyph to begin with }
    GlobalMask: LongWord;
    function MaskOf(Tag: THbTag): LongWord;
    function ShiftOf(Tag: THbTag): Byte;
    { for the value 1 }
    function OneMaskOf(Tag: THbTag): LongWord;
    function NeedsFallback(Tag: THbTag): Boolean;
    { whether the font has it in that table for the script and language }
    function HasFeature(Table: THbTableIndex; Tag: THbTag): Boolean;
    { the numbers of all lookups of the stage that the feature of GSUB is in }
    function StageLookups(Tag: THbTag): TArray<LongInt>;
    procedure Apply(Table: THbTableIndex; Font: THbFont; Buffer: THarfBuzzBuffer);
  end;

  { collects what is wanted, and then makes a map of it }
  THbMapBuilder = class
  private type
    { a feature as it was asked for }
    TFeature = record
      Tag: THbTag;
      Number, MaxValue, DefaultValue: LongWord;
      Flags: THbFeatureFlags;
      Stage: THbNumberPair;
    end;
    { where a function is called in between }
    TStage = record
      Index: LongInt;
      Pause: THbPauseFunction;
    end;
  private
    FFace: THbFace;
    { in the order in which they were asked for }
    FFeatures: array of TFeature;
    FStages: array[THbTableIndex] of array of TStage;
    FCurrentStage: THbNumberPair;
    FScript, FLanguage: THbNumberPair;
    { the same feature asked for twice }
    procedure MergeFeatures;
    procedure AddPause(Table: THbTableIndex; Pause: THbPauseFunction);
  public
    ChosenScript: THbTagPair;
    FoundScript: THbFlagPair;
    constructor Create(Face: THbFace; Script: THbScript; const Language: RawByteString);
    { a feature that is off at first, or on for the whole text }
    procedure AddFeature(Tag: THbTag; Flags: THbFeatureFlags = []; Value: LongWord = 1);
    procedure EnableFeature(Tag: THbTag; Flags: THbFeatureFlags = []; Value: LongWord = 1);
    procedure DisableFeature(Tag: THbTag);
    function HasFeature(Tag: THbTag): Boolean;
    { what comes after it is applied after all that was before it }
    procedure AddGsubPause(Pause: THbPauseFunction = nil);
    { the features may be in any order }
    procedure Compile(Map: THbMap);
  end;

implementation

uses harfbuzz.tag, harfbuzz.apply;

const
  kMaxBits = 8;
  { the bits below are kHbUnsafeToBreak and its like }
  kFirstBit = 4;
  kGlobalShift = 31;
  kGlobalMask = LongWord($80000000);

{ THbMap }

function THbMap.Find(Tag: THbTag): LongInt;
var Lo, Hi, M: LongInt;
begin
  { they are in order, so it is halved again and again }
  Lo := 0;
  Hi := High(FFeatures);
  while Lo <= Hi do
  begin
    M := (Lo + Hi) div 2;
    if FFeatures[M].Tag = Tag then Exit(M);
    if FFeatures[M].Tag < Tag then Lo := M + 1 else Hi := M - 1;
  end;
  Result := -1;
end;

{ 0 if the font doesn't have it }
function THbMap.MaskOf(Tag: THbTag): LongWord;
var I: LongInt;
begin
  I := Find(Tag);
  if I < 0 then Result := 0 else Result := FFeatures[I].Mask;
end;

{ where its value begins in the mask }
function THbMap.ShiftOf(Tag: THbTag): Byte;
var I: LongInt;
begin
  I := Find(Tag);
  if I < 0 then Result := 0 else Result := FFeatures[I].Shift;
end;

{ the mask for the value 1 }
function THbMap.OneMaskOf(Tag: THbTag): LongWord;
var I: LongInt;
begin
  I := Find(Tag);
  if I < 0 then Result := 0 else Result := FFeatures[I].OneMask;
end;

{ the caller has to do it by himself }
function THbMap.NeedsFallback(Tag: THbTag): Boolean;
var I: LongInt;
begin
  I := Find(Tag);
  Result := (I >= 0) and FFeatures[I].NeedsFallback;
end;

{ GSUB may have it while GPOS doesn't }
function THbMap.HasFeature(Table: THbTableIndex; Tag: THbTag): Boolean;
var I: LongInt;
begin
  I := Find(Tag);
  Result := (I >= 0) and (FFeatures[I].Index[Table] <> kHbNotFound);
end;

{ for a shaper that wants to try them }
function THbMap.StageLookups(Tag: THbTag): TArray<LongInt>;
var I, Stage, First, Last: LongInt;
begin
  Result := nil;
  I := Find(Tag);
  if I < 0 then Exit;
  Stage := FFeatures[I].Stage[kHbGsub];
  { it is in none of them }
  if Stage > Length(FStages[kHbGsub]) then Exit;
  { a stage begins where the one before it ends }
  if Stage = 0 then First := 0 else First := FStages[kHbGsub][Stage - 1].LastLookup;
  if Stage < Length(FStages[kHbGsub]) then Last := FStages[kHbGsub][Stage].LastLookup
  else Last := Length(FLookups[kHbGsub]);
  SetLength(Result, Last - First);
  for I := First to Last - 1 do Result[I - First] := FLookups[kHbGsub][I].Index;
end;

{ all stages in their order }
procedure THbMap.Apply(Table: THbTableIndex; Font: THbFont; Buffer: THarfBuzzBuffer);
var Context: THbApplyContext; Stage, I: LongInt;
begin
  Context := THbApplyContext.Create(Table, Font, Buffer);
  try
    I := 0;
    for Stage := 0 to High(FStages[Table]) do
    begin
      while I < FStages[Table][Stage].LastLookup do
      begin
        { how this lookup treats joiners is set anew each time }
        with FLookups[Table][I] do
        begin
          Context.LookupMask := Mask;
          Context.AutoZwnj := AutoZwnj;
          Context.AutoZwj := AutoZwj;
          Context.Random := Random;
          Context.PerSyllable := PerSyllable;
          Context.Apply(Index);
        end;
        Inc(I);
      end;
      { a pause may have put other glyphs there }
      if Assigned(FStages[Table][Stage].Pause) and FStages[Table][Stage].Pause(Font, Buffer) then
        Buffer.UpdateDigest;
    end;
  finally
    Context.Free;
  end;
end;

{ THbMapBuilder }

constructor THbMapBuilder.Create(Face: THbFace; Script: THbScript; const Language: RawByteString);
var Scripts, Languages: TArray<THbTag>; Table: THbTableIndex;
begin
  FFace := Face;
  { a script and a language may have several tags, old ones and new ones }
  HbTagsFromScriptAndLanguage(Script, Language, Scripts, Languages);
  for Table := kHbGsub to kHbGpos do
  begin
    { the best of the tags that the font has }
    FoundScript[Table] := Face.Table[Table].SelectScript(Scripts, FScript[Table], ChosenScript[Table]);
    FLanguage[Table] := Face.Table[Table].SelectLanguage(FScript[Table], Languages);
  end;
end;

{ what is asked for, one feature after the other }
procedure THbMapBuilder.AddFeature(Tag: THbTag; Flags: THbFeatureFlags; Value: LongWord);
var F: TFeature;
begin
  if Tag = 0 then Exit;
  F.Tag := Tag;
  F.Number := Length(FFeatures);
  { the largest value that will be needed }
  F.MaxValue := Value;
  F.Flags := Flags;
  { what isn't for the whole text is off until it is asked for }
  if kHbGlobal in Flags then F.DefaultValue := Value else F.DefaultValue := 0;
  F.Stage := FCurrentStage;
  { it goes at the end }
  Insert(F, FFeatures, Length(FFeatures));
end;

{ on for the whole text }
procedure THbMapBuilder.EnableFeature(Tag: THbTag; Flags: THbFeatureFlags; Value: LongWord);
begin
  AddFeature(Tag, Flags + [kHbGlobal], Value);
end;

{ the value 0 for the whole text }
procedure THbMapBuilder.DisableFeature(Tag: THbTag);
begin
  AddFeature(Tag, [kHbGlobal], 0);
end;

{ whether the font has it for this language }
function THbMapBuilder.HasFeature(Tag: THbTag): Boolean;
var Table: THbTableIndex; F: LongInt;
begin
  for Table := kHbGsub to kHbGpos do
    for F in FFace.Table[Table].LanguageFeatures(FScript[Table], FLanguage[Table]) do
      if FFace.Table[Table].FeatureTag(F) = Tag then Exit(True);
  Result := False;
end;

{ the function is called when this stage is done }
procedure THbMapBuilder.AddPause(Table: THbTableIndex; Pause: THbPauseFunction);
var S: TStage;
begin
  S.Index := FCurrentStage[Table];
  S.Pause := Pause;
  Insert(S, FStages[Table], Length(FStages[Table]));
  { what comes now belongs to the next stage }
  Inc(FCurrentStage[Table]);
end;

procedure THbMapBuilder.AddGsubPause(Pause: THbPauseFunction);
begin
  AddPause(kHbGsub, Pause);
end;

{ sorted by their tags; of those that were given more than once, the last ones win }
procedure THbMapBuilder.MergeFeatures;
var I, J: LongInt; F: TFeature; Table: THbTableIndex;
begin
  for I := 1 to High(FFeatures) do
  begin
    F := FFeatures[I];
    J := I;
    { those with the same tag stay in the order in which they came }
    while (J > 0) and (FFeatures[J - 1].Tag > F.Tag) do
    begin
      FFeatures[J] := FFeatures[J - 1];
      Dec(J);
    end;
    { sorted by tag now }
    FFeatures[J] := F;
  end;
  if FFeatures = nil then Exit;
  { J is the last one that is kept }
  J := 0;
  for I := 1 to High(FFeatures) do
    if FFeatures[I].Tag <> FFeatures[J].Tag then
    begin
      Inc(J);
      { a new tag }
      FFeatures[J] := FFeatures[I];
    end
    else begin
      { on for the whole text, so it takes the place of what was there }
      if kHbGlobal in FFeatures[I].Flags then
      begin
        Include(FFeatures[J].Flags, kHbGlobal);
        FFeatures[J].MaxValue := FFeatures[I].MaxValue;
        FFeatures[J].DefaultValue := FFeatures[I].DefaultValue;
      end
      { for a part of the text only, so the mask has to have room for both }
      else begin
        Exclude(FFeatures[J].Flags, kHbGlobal);
        if FFeatures[I].MaxValue > FFeatures[J].MaxValue then FFeatures[J].MaxValue := FFeatures[I].MaxValue;
      end;
      if kHbHasFallback in FFeatures[I].Flags then Include(FFeatures[J].Flags, kHbHasFallback);
      { it is done at the earlier of the two places }
      for Table := kHbGsub to kHbGpos do
        if FFeatures[I].Stage[Table] < FFeatures[J].Stage[Table] then
          FFeatures[J].Stage[Table] := FFeatures[I].Stage[Table];
    end;
  SetLength(FFeatures, J + 1);
end;

{ makes the map: bits for the features, and lookups in stages }
procedure THbMapBuilder.Compile(Map: THbMap);
var
  Table: THbTableIndex; Required, RequiredStage, Variation: THbNumberPair;
  RequiredTag: THbTagPair; OfLanguage: array[THbTableIndex] of TArray<LongInt>;
  I, F, NextBit, Bits, Stage, Previous, StageIndex: LongInt; Found: Boolean; M: THbMap.TFeature;
  S: THbMap.TStage;

  { the lookups of one feature go to the end of the list }
  procedure AddLookups(Feature: LongInt; const Values: THbLookupMap);
  var L: LongInt; New: THbLookupMap;
  begin
    { the font doesn't have it }
    if Feature = kHbNotFound then Exit;
    { all have the same mask and flags }
    New := Values;
    { a variable font may have others with its settings }
    for L in FFace.Table[Table].FeatureLookups(Feature, Variation[Table]) do
    begin
      { the font names one that it doesn't have }
      if L >= FFace.Table[Table].LookupCount then Continue;
      New.Index := L;
      Insert(New, Map.FLookups[Table], Length(Map.FLookups[Table]));
    end;
  end;

  { those from First on are sorted by their numbers, and each is there once }
  procedure MergeLookups(First: LongInt);
  var I, J: LongInt; L: THbLookupMap;
  begin
    { one or none }
    if First + 1 >= Length(Map.FLookups[Table]) then Exit;
    for I := First + 1 to High(Map.FLookups[Table]) do
    begin
      { it moves up until the one before it is smaller }
      L := Map.FLookups[Table][I];
      J := I;
      while (J > First) and (Map.FLookups[Table][J - 1].Index > L.Index) do
      begin
        Map.FLookups[Table][J] := Map.FLookups[Table][J - 1];
        Dec(J);
      end;
      Map.FLookups[Table][J] := L;
    end;
    J := First;
    for I := First + 1 to High(Map.FLookups[Table]) do
      { one more }
      if Map.FLookups[Table][I].Index <> Map.FLookups[Table][J].Index then
      begin
        Inc(J);
        Map.FLookups[Table][J] := Map.FLookups[Table][I];
      end
      else begin
        { the same one for two features: it is on for both }
        L := Map.FLookups[Table][I];
        with Map.FLookups[Table][J] do
        begin
          { it is for all glyphs that one of the features is for }
          Mask := Mask or L.Mask;
          { it only passes over joiners if both would }
          AutoZwnj := AutoZwnj and L.AutoZwnj;
          AutoZwj := AutoZwj and L.AutoZwj;
        end;
      end;
    { each is there once now }
    SetLength(Map.FLookups[Table], J + 1);
  end;

var L: THbLookupMap;
begin
  Map.GlobalMask := kGlobalMask;
  Map.ChosenScript := ChosenScript;
  Map.FoundScript := FoundScript;
  for Table := kHbGsub to kHbGpos do
  begin
    Required[Table] := FFace.Table[Table].RequiredFeature(FScript[Table], FLanguage[Table]);
    RequiredStage[Table] := 0;
    { which changes there are for the settings of a variable font }
    Variation[Table] := FFace.Table[Table].FindVariation(FFace.Font.Coords);
    RequiredTag[Table] := 0;
    if Required[Table] <> kHbNotFound then RequiredTag[Table] := FFace.Table[Table].FeatureTag(Required[Table]);
    OfLanguage[Table] := FFace.Table[Table].LanguageFeatures(FScript[Table], FLanguage[Table]);
  end;
  MergeFeatures;

  { a bit of the mask for each feature that isn't simply on everywhere, or several if it has other values than 1 }
  NextBit := kFirstBit;
  for I := 0 to High(FFeatures) do
    with FFeatures[I] do
    begin
      { it needs no bit of its own, as all glyphs have the last one }
      if (kHbGlobal in Flags) and (MaxValue = 1) then Bits := 0
      { it is off everywhere }
      else if MaxValue = 0 then Continue
      else begin
        { as many bits as the largest value has }
        Bits := BsrDWord(MaxValue) + 1;
        if Bits > kMaxBits then Bits := kMaxBits;
      end;
      { there is no bit left for it }
      if NextBit + Bits >= kGlobalShift then Continue;
      Found := False;
      for Table := kHbGsub to kHbGpos do
      begin
        { the font wants it always, but still at the stage it is asked for }
        if RequiredTag[Table] = Tag then RequiredStage[Table] := Stage[Table];
        M.Index[Table] := kHbNotFound;
        for F in OfLanguage[Table] do
          if FFace.Table[Table].FeatureTag(F) = Tag then
          begin
            M.Index[Table] := F;
            Found := True;
            Break;
          end;
      end;
      { the font has it for another script or language }
      if not Found and (kHbGlobalSearch in Flags) then
        for Table := kHbGsub to kHbGpos do
        begin
          M.Index[Table] := FFace.Table[Table].FindFeature(Tag);
          if M.Index[Table] <> kHbNotFound then Found := True;
        end;
      { nobody can do anything about it }
      if not Found and not (kHbHasFallback in Flags) then Continue;
      { one that is there gets its place in the map }
      M.Tag := Tag;
      M.Stage := Stage;
      M.AutoZwnj := not (kHbManualZwnj in Flags);
      M.AutoZwj := not (kHbManualZwj in Flags);
      M.Random := kHbRandom in Flags;
      M.PerSyllable := kHbPerSyllable in Flags;
      { a feature that is only on or off for all needs no bit of its own }
      if Bits = 0 then
      begin
        M.Shift := kGlobalShift;
        M.Mask := kGlobalMask;
      end
      { as many bits as its values need }
      else begin
        M.Shift := NextBit;
        { the bits from NextBit on }
        M.Mask := LongWord(1) shl (NextBit + Bits) - LongWord(1) shl NextBit;
        Inc(NextBit, Bits);
        Map.GlobalMask := Map.GlobalMask or (DefaultValue shl M.Shift and M.Mask);
      end;
      M.OneMask := LongWord(1) shl M.Shift and M.Mask;
      { the shaper has to help }
      M.NeedsFallback := not Found;
      Insert(M, Map.FFeatures, Length(Map.FFeatures));
    end;

  { the last stage ends here }
  AddPause(kHbGsub, nil);
  AddPause(kHbGpos, nil);
  for Table := kHbGsub to kHbGpos do
  begin
    StageIndex := 0;
    Previous := 0;
    for Stage := 0 to FCurrentStage[Table] - 1 do
    begin
      { what the font wants always, whatever is asked for }
      if (Required[Table] <> kHbNotFound) and (RequiredStage[Table] = Stage) then
      begin
        L := Default(THbLookupMap);
        L.AutoZwnj := True;
        L.AutoZwj := True;
        L.Mask := kGlobalMask;
        AddLookups(Required[Table], L);
      end;
      { then all features of this stage }
      for I := 0 to High(Map.FFeatures) do
        if Map.FFeatures[I].Stage[Table] = Stage then
        begin
          M := Map.FFeatures[I];
          L.AutoZwnj := M.AutoZwnj;
          L.AutoZwj := M.AutoZwj;
          L.Random := M.Random;
          L.PerSyllable := M.PerSyllable;
          L.Mask := M.Mask;
          AddLookups(M.Index[Table], L);
        end;
      { in the order in which the font has them, as its maker meant it }
      MergeLookups(Previous);
      Previous := Length(Map.FLookups[Table]);
      { something is to be done after this stage }
      if (StageIndex < Length(FStages[Table])) and (FStages[Table][StageIndex].Index = Stage) then
      begin
        S.LastLookup := Previous;
        S.Pause := FStages[Table][StageIndex].Pause;
        Insert(S, Map.FStages[Table], Length(Map.FStages[Table]));
        Inc(StageIndex);
      end;
    end;
  end;
end;

end.
