{ harfbuzz.shaper_use - The universal shaper, for some 90 scripts: puts the
  parts of a syllable in the order that fonts expect. After HarfBuzz
  d639197ed529's src/hb-ot-shaper-use.cc, which Chromium 150 has. Copyright
  2015 Mozilla Foundation and Google, Inc. Pascal version copyright (c) 2026
  Andrew Christison. MIT licence, see licences/harfbuzz.txt. }
unit harfbuzz.shaper_use;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper, harfbuzz.shaper_syllabic,
  harfbuzz.shaper_arabic;

type
  THbUniversalShaper = class(THbSyllabicShaper)
  private
    FRphfMask: LongWord;
    { for isol, init, medi and fina of whole syllables, and for all of them }
    FFormMasks: array[0..3] of LongWord;
    FAllForms: LongWord;
    { for scripts whose letters join, else nil }
    FJoining: THbArabicJoining;
    { the steps between the lookups }
    function SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    procedure SetupRphfMask(Buffer: THarfBuzzBuffer);
    procedure SetupFormMasks(Buffer: THarfBuzzBuffer);
    function ClearSubstituted(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { what became a reph is remembered }
    function RecordRphf(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    function RecordPref(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { and is then moved }
    function Reorder(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    procedure ReorderSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
  public
    destructor Destroy; override;
    { the features in the order of Microsoft's specification }
    procedure CollectFeatures(Builder: THbMapBuilder); override;
    procedure Prepare; override;
    procedure PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    class function ZeroWidthMarks: THbZeroWidthMarks; override;
  end;

{ many scripts of Asia go through here }
implementation

{$I harfbuzz.shaper_use_data.inc}

{ letters are put together by these }
const
  kBasicFeatures: array[0..6] of string[4] = ('rkrf', 'abvf', 'blwf', 'half', 'pstf', 'vatu', 'cjct');
  { forms by the place in a word }
  kFormFeatures: array[0..3] of string[4] = ('isol', 'init', 'medi', 'fina');
  kIsol = 0;
  kInit = 1;
  kMedi = 2;
  kFina = 3;
  kNoForm = 4;
  { for the look, after all is in its place }
  kOtherFeatures: array[0..4] of string[4] = ('abvs', 'blws', 'haln', 'pres', 'psts');
  { what comes behind the base }
  kPostBase = [kUseFAbv, kUseFBlw, kUseFPst, kUseFMAbv, kUseFMBlw, kUseFMPst, kUseMAbv, kUseMBlw, kUseMPst, kUseMPre,
    kUseVAbv, kUseVBlw, kUseVPst, kUseVPre, kUseVMAbv, kUseVMBlw, kUseVMPst, kUseVMPre];

{ looks it up in the table }
function CategoryOf(C: LongWord): Byte;
var Low_, High_, Middle: LongInt;
begin
  { ranges, sorted by their first character }
  Low_ := 0;
  High_ := High(kUseCategories);
  { the last one that isn't after C }
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_ + 1) div 2;
    if kUseCategories[Middle] shr 8 <= C then Low_ := Middle else High_ := Middle - 1;
  end;
  Result := kUseCategories[Low_] and $FF;
end;

{ only some scripts have it }
destructor THbUniversalShaper.Destroy;
begin
  FJoining.Free;
  inherited;
end;

{ the same stages for every script }
procedure THbUniversalShaper.CollectFeatures(Builder: THbMapBuilder);
var I: LongInt;
begin
  { the text is cut first }
  Builder.AddGsubPause(SetupSyllables);
  Builder.EnableFeature(HbTag('locl'), [kHbPerSyllable]);
  Builder.EnableFeature(HbTag('ccmp'), [kHbPerSyllable]);
  Builder.EnableFeature(HbTag('nukt'), [kHbPerSyllable]);
  Builder.EnableFeature(HbTag('akhn'), [kHbManualZwj, kHbPerSyllable]);
  { what these two change is noted }
  Builder.AddGsubPause(ClearSubstituted);
  Builder.AddFeature(HbTag('rphf'), [kHbManualZwj, kHbPerSyllable]);
  Builder.AddGsubPause(RecordRphf);
  Builder.AddGsubPause(ClearSubstituted);
  Builder.EnableFeature(HbTag('pref'), [kHbManualZwj, kHbPerSyllable]);
  Builder.AddGsubPause(RecordPref);
  { the letters of the syllable }
  for I := 0 to High(kBasicFeatures) do
    Builder.EnableFeature(HbTag(kBasicFeatures[I]), [kHbManualZwj, kHbPerSyllable]);
  { now each part goes to its place }
  Builder.AddGsubPause(Reorder);
  { forms at the start and at the end of a word }
  for I := 0 to High(kFormFeatures) do Builder.AddFeature(HbTag(kFormFeatures[I]));
  Builder.AddGsubPause;
  { the last touch }
  for I := 0 to High(kOtherFeatures) do Builder.EnableFeature(HbTag(kOtherFeatures[I]), [kHbManualZwj]);
end;

procedure THbUniversalShaper.Prepare;
var I: LongInt;
begin
  { a mask is 0 if the font lacks the feature }
  FRphfMask := Plan.Map.OneMaskOf(HbTag('rphf'));
  { for these the letters decide on the shape, not the syllables }
  if THbArabicJoining.IsFor(Plan.Properties.Script) then FJoining := THbArabicJoining.Create(Plan.Map);
  FAllForms := 0;
  for I := 0 to 3 do
  begin
    FFormMasks[I] := Plan.Map.OneMaskOf(HbTag(kFormFeatures[I]));
    { it is on for all, so there is nothing to choose }
    if FFormMasks[I] = Plan.Map.GlobalMask then FFormMasks[I] := 0;
    FAllForms := FAllForms or FFormMasks[I];
  end;
end;

{ vowels that can't stand together }
procedure THbUniversalShaper.PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
  HbApplyVowelConstraints(Buffer);
end;

{ what each character is }
procedure THbUniversalShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
var I: LongInt;
begin
  if FJoining <> nil then FJoining.SetupMasks(Buffer, Plan.Properties.Script);
  { only now, as the joining needed the same memory }
  for I := 0 to Buffer.Len - 1 do Buffer.Info[I].ShaperCategory := CategoryOf(Buffer.Info[I].Codepoint);
end;

function THbUniversalShaper.SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var
  I, J, Count, Start, End_: LongInt; Machine: THbSyllableMachine; Indices: TArray<LongInt>; Info: PHbGlyphInfo;
begin
  Result := False;
  Info := Buffer.Info;
  { grapheme joiners and the like don't matter, nor does a non-joiner before a mark }
  SetLength(Indices, Buffer.Len);
  Count := 0;
  for I := 0 to Buffer.Len - 1 do
  begin
    if Info[I].ShaperCategory = kUseCGJ then Continue;
    if Info[I].ShaperCategory = kUseZWNJ then
    begin
      J := I + 1;
      while (J < Buffer.Len) and (Info[J].ShaperCategory = kUseCGJ) do Inc(J);
      { it is as if it were not there }
      if (J < Buffer.Len) and Info[J].IsUnicodeMark then Continue;
    end;
    Indices[Count] := I;
    Inc(Count);
  end;
  { now the tables of the machine }
  SetLength(Indices, Count);
  { which column a category is in }
  Machine.Columns := @kUseColumns;
  Machine.Moves := @kUseMoves;
  Machine.Ends := @kUseEnds;
  Machine.LastCategory := High(kUseColumns);
  Machine.ColumnCount := Length(kUseMoves[0]);
  Machine.BrokenKind := kUseBrokenCluster;
  { which letters belong together }
  HbFindSyllablesOf(Buffer, Machine, Indices);
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    { a line may not end within a syllable }
    Buffer.UnsafeToBreak(Start, End_);
    Start := End_;
  end;
  SetupRphfMask(Buffer);
  SetupFormMasks(Buffer);
end;

{ of the first three, or of a letter that is always a repha }
procedure THbUniversalShaper.SetupRphfMask(Buffer: THarfBuzzBuffer);
var Start, End_, Limit, I: LongInt;
begin
  if FRphfMask = 0 then Exit;
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    Limit := Start + 3;
    { it is a repha already, so it is only this one }
    if Buffer.Info[Start].ShaperCategory = kUseR then Limit := Start + 1;
    if Limit > End_ then Limit := End_;
    for I := Start to Limit - 1 do Buffer.Info[I].Mask := Buffer.Info[I].Mask or FRphfMask;
    Start := End_;
  end;
end;

{ where in a word a syllable is }
procedure THbUniversalShaper.SetupFormMasks(Buffer: THarfBuzzBuffer);
var Start, End_, LastStart: LongInt; LastForm: Byte; Joined: Boolean;

  procedure SetForm(From, To_: LongInt);
  var I: LongInt;
  begin
    for I := From to To_ - 1 do
      Buffer.Info[I].Mask := Buffer.Info[I].Mask and not FAllForms or FFormMasks[LastForm];
  end;

begin
  { the letters have their shapes already }
  if (FJoining <> nil) or (FAllForms = 0) then Exit;
  LastStart := 0;
  LastForm := kNoForm;
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    { no letters of a word, so what follows begins a new one }
    if Buffer.Info[Start].Syllable and $F in [kUseHieroglyphCluster, kUseNonCluster] then LastForm := kNoForm
    else begin
      Joined := LastForm in [kFina, kIsol];
      if Joined then
      begin
        { the one before is not the last one after all }
        if LastForm = kFina then LastForm := kMedi else LastForm := kInit;
        SetForm(LastStart, Start);
        LastForm := kFina;
      end
      { a word of one syllable }
      else LastForm := kIsol;
      { the syllable itself, until the next one comes }
      SetForm(Start, End_);
    end;
    LastStart := Start;
    Start := End_;
  end;
end;

{ so that only new changes are seen }
function THbUniversalShaper.ClearSubstituted(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do Buffer.Info[I].ClearSubstituted;
  Result := False;
end;

{ looks for the reph after its feature }
function THbUniversalShaper.RecordRphf(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_, I: LongInt;
begin
  Result := False;
  if FRphfMask = 0 then Exit;
  Start := 0;
  { one syllable after the other }
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    { only those with the mask }
    I := Start;
    { the first one that the font has changed }
    while (I < End_) and (Buffer.Info[I].Mask and FRphfMask <> 0) do
    begin
      if Buffer.Info[I].Substituted then
      begin
        Buffer.Info[I].ShaperCategory := kUseR;
        Break;
      end;
      Inc(I);
    end;
    Start := End_;
  end;
end;

{ it goes where a vowel on the left goes }
function THbUniversalShaper.RecordPref(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_, I: LongInt;
begin
  Result := False;
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    { the first one that the font has changed }
    for I := Start to End_ - 1 do
      if Buffer.Info[I].Substituted then
      begin
        Buffer.Info[I].ShaperCategory := kUseVPre;
        Break;
      end;
    Start := End_;
  end;
end;

{ one that is still a sign of its own }
function IsHalant(const Info: THbGlyphInfo): Boolean; inline;
begin
  Result := (Info.ShaperCategory in [kUseH, kUseHVM, kUseIS]) and not Info.Ligated;
end;

{ the reph goes to the end, and vowels for the left to the start }
procedure THbUniversalShaper.ReorderSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var I, Target: LongInt; Info: PHbGlyphInfo; IsPostBase: Boolean;
begin
  { other kinds stay as they are }
  if not (Buffer.Info[Start].Syllable and $F in [kUseViramaTerminatedCluster, kUseSakotTerminatedCluster,
    kUseStandardCluster, kUseSymbolCluster, kUseBrokenCluster]) then Exit;
  Info := Buffer.Info;
  { a repha goes behind the letter }
  if (Info[Start].ShaperCategory = kUseR) and (End_ - Start > 1) then
    for I := Start + 1 to End_ - 1 do
    begin
      { up to the first thing that comes after the letter }
      IsPostBase := (Info[I].ShaperCategory in kPostBase) or IsHalant(Info[I]);
      if not IsPostBase and (I < End_ - 1) then Continue;
      Target := I;
      if IsPostBase then Dec(Target);
      Buffer.MergeClusters(Start, Target + 1);
      HbMoveGlyph(Info, Start, Target);
      Break;
    end;
  { a vowel on the left goes to the front, or behind the last halant }
  Target := Start;
  for I := Start to End_ - 1 do
    if IsHalant(Info[I]) then Target := I + 1
    { only the first part of what the font took apart }
    else if (Info[I].ShaperCategory in [kUseVPre, kUseVMPre]) and (Info[I].LigComponent = 0) and (Target < I) then
    begin
      Buffer.MergeClusters(Target, I + 1);
      HbMoveGlyph(Info, I, Target);
    end;
end;

function THbUniversalShaper.Reorder(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  { a syllable without a letter gets a circle to stand on }
  Result := HbInsertDottedCircles(Font, Buffer, kUseBrokenCluster, kUseB, kUseR);
  { one after the other }
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    ReorderSyllable(Buffer, Start, End_);
    Start := End_;
  end;
end;

{ marks lose their width before GPOS }
class function THbUniversalShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbZeroWidthEarly;
end;

end.
