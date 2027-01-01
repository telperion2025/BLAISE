{ harfbuzz.shaper_myanmar - Burmese: puts the parts of a syllable in the order
  that fonts expect. After HarfBuzz d639197ed529's src/hb-ot-shaper-
  myanmar.cc, which Chromium 150 has. Copyright 2011-2013 Google, Inc. Pascal
  version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt. }
unit harfbuzz.shaper_myanmar;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper, harfbuzz.shaper_syllabic;

type
  { for fonts that follow Unicode }
  THbMyanmarShaper = class(THbSyllabicShaper)
  private
    { cuts the text into syllables }
    function SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { puts them in the order in which they are shown }
    function Reorder(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    procedure ReorderSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
  public
    procedure CollectFeatures(Builder: THbMapBuilder); override;
    { without the exceptions that India needs }
    function Compose(A, B: LongWord; out AB: LongWord): Boolean; override;
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    class function ZeroWidthMarks: THbZeroWidthMarks; override;
  end;

  { Zawgyi, an old way to write Burmese that has a character for every shape, so that nothing may be done }
  THbZawgyiShaper = class(THbShaper)
  public
    class function Normalization: THbNormalization; override;
    class function ZeroWidthMarks: THbZeroWidthMarks; override;
    class function FallbackPosition: Boolean; override;
  end;

implementation

uses harfbuzz.shaper_indic_table;

const
  { one after another }
  kBasicFeatures: array[0..3] of string[4] = ('rphf', 'pref', 'blwf', 'pstf');
  { all together }
  kOtherFeatures: array[0..3] of string[4] = ('pres', 'abvs', 'blws', 'psts');
  kConsonants = [kOtC, kOtCS, kOtRa, kOtIV, kOtGB, kOtDOTTEDCIRCLE];

procedure THbMyanmarShaper.CollectFeatures(Builder: THbMapBuilder);
var I: LongInt;
begin
  Builder.AddGsubPause(SetupSyllables);
  Builder.EnableFeature(HbTag('locl'), [kHbPerSyllable]);
  Builder.EnableFeature(HbTag('ccmp'), [kHbPerSyllable]);
  Builder.AddGsubPause(Reorder);
  for I := 0 to High(kBasicFeatures) do
  begin
    { a joiner has a meaning here, so it is not passed over }
    Builder.EnableFeature(HbTag(kBasicFeatures[I]), [kHbManualZwj, kHbPerSyllable]);
    Builder.AddGsubPause;
  end;
  { forms that are wanted for all glyphs }
  for I := 0 to High(kOtherFeatures) do Builder.EnableFeature(HbTag(kOtherFeatures[I]), [kHbManualZwj]);
end;

{ as Unicode has it }
function THbMyanmarShaper.Compose(A, B: LongWord; out AB: LongWord): Boolean;
begin
  Result := HbCompose(A, B, AB);
end;

{ what each character is }
procedure THbMyanmarShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
var I: LongInt; Position: Byte;
begin
  for I := 0 to Buffer.Len - 1 do
    HbIndicPropertiesOf(Buffer.Info[I].Codepoint, Buffer.Info[I].ShaperCategory, Position);
end;

{ finds the syllables }
function THbMyanmarShaper.SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  { which letters belong together }
  HbFindSyllables(Buffer, HbMyanmarMachine);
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

{ by the place in the syllable }
function ComparePositions(const A, B: THbGlyphInfo): LongInt;
begin
  Result := LongInt(A.ShaperAuxiliary) - LongInt(B.ShaperAuxiliary);
end;

{ one syllable }
procedure THbMyanmarShaper.ReorderSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var I, Base, First, FirstLeft, LastLeft: LongInt; Info: PHbGlyphInfo; Position: Byte; HasReph: Boolean;
begin
  { only real syllables }
  if not (Buffer.Info[Start].Syllable and $F in [kMyanmarBrokenCluster, kMyanmarConsonantSyllable]) then Exit;
  Info := Buffer.Info;
  { ra, asat and virama in front become kinzi, which goes above the letter }
  HasReph := (Start + 3 <= End_) and (Info[Start].ShaperCategory = kOtRa) and
    (Info[Start + 1].ShaperCategory = kOtAs) and (Info[Start + 2].ShaperCategory = kOtH);
  First := Start;
  { the letter comes after these three }
  if HasReph then Inc(First, 3);
  Base := Start;
  { the first letter after that }
  for I := First to End_ - 1 do
    if (Info[I].ShaperCategory in kConsonants) and not Info[I].Ligated then
    begin
      Base := I;
      Break;
    end;

  { ShaperAuxiliary is where in the syllable it goes }
  for I := Start to First - 1 do Info[I].ShaperAuxiliary := kPosAfterMain;
  for I := First to Base - 1 do Info[I].ShaperAuxiliary := kPosPreC;
  if Base > First then First := Base;
  if First < End_ then Info[First].ShaperAuxiliary := kPosBaseC;
  Position := kPosAfterMain;
  for I := First + 1 to End_ - 1 do
    case Info[I].ShaperCategory of
      kOtMR: Info[I].ShaperAuxiliary := kPosPreC;
      kOtVPre: Info[I].ShaperAuxiliary := kPosPreM;
      { a selector stays with its letter }
      kOtVS: Info[I].ShaperAuxiliary := Info[I - 1].ShaperAuxiliary;
      { the first vowels below, and what comes after them }
      kOtVBlw:
      begin
        { it goes below, but only if nothing is behind it yet }
        if Position = kPosAfterMain then Position := kPosBelowC
        else if Position <> kPosBelowC then Position := kPosAfterSub;
        Info[I].ShaperAuxiliary := Position;
      end;
      { a mark above }
      kOtA:
        if Position = kPosBelowC then Info[I].ShaperAuxiliary := kPosBeforeSub
        else Info[I].ShaperAuxiliary := Position;
    { everything else goes on at the last place }
    else
      if Position = kPosBelowC then Position := kPosAfterSub;
      Info[I].ShaperAuxiliary := Position;
    end;
  { those with the same place stay in their order }
  Buffer.Sort(Start, End_, ComparePositions);

  { several vowels on the left are in the other order, but each keeps its selectors after it }
  FirstLeft := End_;
  LastLeft := End_;
  for I := Start to End_ - 1 do
    if Info[I].ShaperAuxiliary = kPosPreM then
    begin
      if FirstLeft = End_ then FirstLeft := I;
      LastLeft := I;
    end;
  { one of them at most, so there is nothing to turn round }
  if FirstLeft >= LastLeft then Exit;
  Buffer.ReverseRange(FirstLeft, LastLeft + 1);
  First := FirstLeft;
  for I := FirstLeft to LastLeft do
    { each vowel with its selectors is turned round once more }
    if Info[I].ShaperCategory = kOtVPre then
    begin
      Buffer.ReverseRange(First, I + 1);
      First := I + 1;
    end;
end;

function THbMyanmarShaper.Reorder(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  { a syllable without a letter gets a circle to stand on }
  Result := HbInsertDottedCircles(Font, Buffer, kMyanmarBrokenCluster, kOtDOTTEDCIRCLE);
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
class function THbMyanmarShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbZeroWidthEarly;
end;

{ THbZawgyiShaper }

{ fonts for the old encoding of Myanmar do everything themselves }
class function THbZawgyiShaper.Normalization: THbNormalization;
begin
  Result := kHbNoNormalization;
end;

{ nothing at all is changed }
class function THbZawgyiShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbNoZeroWidthMarks;
end;

class function THbZawgyiShaper.FallbackPosition: Boolean;
begin
  Result := False;
end;

end.
