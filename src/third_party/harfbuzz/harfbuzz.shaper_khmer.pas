{ harfbuzz.shaper_khmer - Khmer: puts the parts of a syllable in the order
  that fonts expect. After HarfBuzz d639197ed529's src/hb-ot-shaper-khmer.cc,
  which Chromium 150 has. Copyright 2011-2012 Google, Inc. Pascal version
  copyright (c) 2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt. }
unit harfbuzz.shaper_khmer;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper, harfbuzz.shaper_syllabic;

type
  { like the scripts of India, but with fewer rules }
  THbKhmerShaper = class(THbSyllabicShaper)
  private type
    { features for a part of a syllable }
    TFeature = (kPref, kBlwf, kAbvf, kPstf, kCfar);
  private
    FMasks: array[TFeature] of LongWord;
    { cuts the text into syllables }
    function SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { brings the parts to the front that are shown there }
    function Reorder(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    procedure ReorderSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
  public
    procedure CollectFeatures(Builder: THbMapBuilder); override;
    procedure OverrideFeatures(Builder: THbMapBuilder); override;
    procedure Prepare; override;
    { vowels with two parts }
    function Decompose(AB: LongWord; out A, B: LongWord): Boolean; override;
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    class function ZeroWidthMarks: THbZeroWidthMarks; override;
  end;

{ it shares the tables with India }
implementation

uses harfbuzz.shaper_indic_table;

const
  { for a part of a syllable }
  kFeatures: array[0..4] of string[4] = ('pref', 'blwf', 'abvf', 'pstf', 'cfar');
  { for all of it }
  kOtherFeatures: array[0..3] of string[4] = ('pres', 'abvs', 'blws', 'psts');

procedure THbKhmerShaper.CollectFeatures(Builder: THbMapBuilder);
var I: LongInt;
begin
  Builder.AddGsubPause(SetupSyllables);
  Builder.AddGsubPause(Reorder);
  Builder.EnableFeature(HbTag('locl'), [kHbPerSyllable]);
  Builder.EnableFeature(HbTag('ccmp'), [kHbPerSyllable]);
  { off until it is known which letters they are for }
  for I := 0 to High(kFeatures) do Builder.AddFeature(HbTag(kFeatures[I]), kHbManualJoiners + [kHbPerSyllable]);
  Builder.AddGsubPause;
  for I := 0 to High(kOtherFeatures) do Builder.AddFeature(HbTag(kOtherFeatures[I]), kHbManualJoiners + [kHbGlobal]);
end;

procedure THbKhmerShaper.OverrideFeatures(Builder: THbMapBuilder);
begin
  { Uniscribe applies it all the time }
  Builder.EnableFeature(HbTag('clig'));
  Builder.DisableFeature(HbTag('liga'));
end;

procedure THbKhmerShaper.Prepare;
var F: TFeature;
begin
  for F := Low(F) to High(F) do FMasks[F] := Plan.Map.OneMaskOf(HbTag(kFeatures[Ord(F)]));
end;

function THbKhmerShaper.Decompose(AB: LongWord; out A, B: LongWord): Boolean;
begin
  case AB of
    { vowels with a part on both sides }
    $17BE, $17BF, $17C0, $17C4, $17C5:
    begin
      A := $17C1;
      { the left part is always the same, and the right one is the vowel
        itself }
      B := AB;
      Result := True;
    end;
  else
    Result := HbDecompose(AB, A, B);
  end;
end;

{ what each character is }
procedure THbKhmerShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
var I: LongInt; Position: Byte;
begin
  for I := 0 to Buffer.Len - 1 do
    HbIndicPropertiesOf(Buffer.Info[I].Codepoint, Buffer.Info[I].ShaperCategory, Position);
end;

{ finds the syllables }
function THbKhmerShaper.SetupSyllables(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  { which letters belong together }
  HbFindSyllables(Buffer, HbKhmerMachine);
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

procedure THbKhmerShaper.ReorderSyllable(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var I, J, Coengs: LongInt; Mask: LongWord; Info: PHbGlyphInfo;
begin
  { only real syllables }
  if not (Buffer.Info[Start].Syllable and $F in [kKhmerBrokenCluster, kKhmerConsonantSyllable]) then Exit;
  Info := Buffer.Info;
  { what follows the first letter goes below, above or behind }
  Mask := FMasks[kBlwf] or FMasks[kAbvf] or FMasks[kPstf];
  for I := Start + 1 to End_ - 1 do Info[I].Mask := Info[I].Mask or Mask;
  Coengs := 0;
  for I := Start + 1 to End_ - 1 do
    if (Info[I].ShaperCategory = kOtH) and (Coengs <= 2) and (I + 1 < End_) then
    begin
      { a sign that puts a letter under another one. With ro it goes to the front }
      Inc(Coengs);
      if Info[I + 1].ShaperCategory = kOtRa then
      begin
        for J := I to I + 1 do Info[J].Mask := Info[J].Mask or FMasks[kPref];
        Buffer.MergeClusters(Start, I + 2);
        HbMoveGlyph(Info, I, Start);
        HbMoveGlyph(Info, I + 1, Start + 1);
        { what comes after ro may have another shape }
        for J := I + 2 to End_ - 1 do Info[J].Mask := Info[J].Mask or FMasks[kCfar];
        Coengs := 2;
      end;
    end
    { a vowel on the left }
    else if Info[I].ShaperCategory = kOtVPre then
    begin
      Buffer.MergeClusters(Start, I + 1);
      HbMoveGlyph(Info, I, Start);
    end;
end;

function THbKhmerShaper.Reorder(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Start, End_: LongInt;
begin
  { a syllable without a letter gets a circle to stand on }
  Result := HbInsertDottedCircles(Font, Buffer, kKhmerBrokenCluster, kOtDOTTEDCIRCLE);
  { one after the other }
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.SyllableEnd(Start);
    ReorderSyllable(Buffer, Start, End_);
    Start := End_;
  end;
end;

{ widths are as the font has them }
class function THbKhmerShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbNoZeroWidthMarks;
end;

end.
