{ harfbuzz.shaper_hangul - Korean: syllables as one character or as their
  letters, by what the font has. After HarfBuzz d639197ed529's src/hb-ot-
  shaper-hangul.cc, which Chromium 150 has. Copyright 2013 Google, Inc. Pascal
  version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt. }
unit harfbuzz.shaper_hangul;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper;

type
  THbHangulShaper = class(THbShaper)
  private
    { for a letter at the start, in the middle and at the end of a syllable; 0 is none of them }
    FMasks: array[0..3] of LongWord;
  public
    procedure CollectFeatures(Builder: THbMapBuilder); override;
    { kerning between the letters of one syllable is off }
    procedure OverrideFeatures(Builder: THbMapBuilder); override;
    { the masks of the three features }
    procedure Prepare; override;
    { letters become syllables, or syllables letters, as the font wants }
    procedure PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    { each letter gets the feature for its place }
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    class function Normalization: THbNormalization; override;
    class function ZeroWidthMarks: THbZeroWidthMarks; override;
  end;

{ the work is all done in PreprocessText }
implementation

uses harfbuzz.unicode, harfbuzz.shaper_syllabic;

{ leading consonants, vowels, trailing consonants }
const
  kFeatures: array[1..3] of string[4] = ('ljmo', 'vjmo', 'tjmo');
  kLeading = 1;
  kVowel = 2;
  kTrailing = 3;

  { how the 11,172 syllables are numbered }
  kLBase = $1100;
  kVBase = $1161;
  kTBase = $11A7;
  kLCount = 19;
  kVCount = 21;
  kTCount = 28;
  kSBase = $AC00;
  kNCount = kVCount * kTCount;
  kSCount = kLCount * kNCount;
  kDottedCircle = $25CC;

{ the old letters are in other blocks }
function IsL(C: LongWord): Boolean; inline;
begin
  Result := ((C >= $1100) and (C <= $115F)) or ((C >= $A960) and (C <= $A97C));
end;

{ vowels }
function IsV(C: LongWord): Boolean; inline;
begin
  Result := ((C >= $1160) and (C <= $11A7)) or ((C >= $D7B0) and (C <= $D7C6));
end;

{ letters at the end }
function IsT(C: LongWord): Boolean; inline;
begin
  Result := ((C >= $11A8) and (C <= $11FF)) or ((C >= $D7CB) and (C <= $D7FB));
end;

{ one that there are whole syllables with }
function IsModernT(C: LongWord): Boolean; inline;
begin
  Result := (C > kTBase) and (C < kTBase + kTCount);
end;

{ marks for tones that are made to go over the letter before }
function IsZeroWidth(Font: THbFont; C: LongWord): Boolean;
var Glyph: LongWord;
begin
  Result := Font.NominalGlyph(C, Glyph) and (Font.GlyphHAdvance(Glyph) = 0);
end;

{ the three features are off for all but the letters that need them }
procedure THbHangulShaper.CollectFeatures(Builder: THbMapBuilder);
var I: LongInt;
begin
  for I := 1 to 3 do Builder.AddFeature(HbTag(kFeatures[I]));
end;

{ Uniscribe doesn't apply it, and some fonts, such as Noto Sans CJK, have things in it that nobody wants }
procedure THbHangulShaper.OverrideFeatures(Builder: THbMapBuilder);
begin
  Builder.DisableFeature(HbTag('calt'));
end;

procedure THbHangulShaper.Prepare;
var I: LongInt;
begin
  for I := 1 to 3 do FMasks[I] := Plan.Map.OneMaskOf(HbTag(kFeatures[I]));
end;

procedure THbHangulShaper.PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont);
var
  { in what was written, the syllable that a tone mark would belong to }
  Start, End_: LongInt;

  { a mark after a syllable goes before it, or stays if it has no width }
  procedure Tone(C: LongWord);
  var Chars: array[0..1] of LongWord;
  begin
    { there is a syllable right before the mark }
    if (Start < End_) and (End_ = Buffer.OutLen) then
    begin
      Buffer.UnsafeToBreakFromOutBuffer(Start, Buffer.Idx);
      if not Buffer.NextGlyph then Exit;
      { one without a width lies over the syllable by itself }
      if not IsZeroWidth(Font, C) then
      begin
        Buffer.MergeOutClusters(Start, End_ + 1);
        HbMoveGlyph(Buffer.OutInfo, End_, Start);
      end;
    end
    { there is nothing that it could belong to, so a circle stands for it }
    else if not (kHbDoNotInsertDottedCircle in Buffer.Flags) and Font.HasGlyph(kDottedCircle) then
    begin
      { the circle comes first if the mark goes over it }
      if IsZeroWidth(Font, C) then
      begin
        Chars[0] := kDottedCircle;
        Chars[1] := C;
      end
      { the mark goes to the left of it }
      else begin
        Chars[0] := C;
        Chars[1] := kDottedCircle;
      end;
      Buffer.ReplaceGlyphs(1, 2, @Chars);
    end
    else Buffer.NextGlyph;
    { the next letter begins something new }
    Start := Buffer.OutLen;
    End_ := Start;
  end;

  { two or three letters. False: L is none that begins a syllable }
  function Letters(L: LongWord): Boolean;
  var V, T, S: LongWord; Count, TIndex: LongInt;
  begin
    { a letter alone is no syllable }
    if not IsL(L) or (Buffer.Idx + 1 >= Buffer.Len) then Exit(False);
    V := Buffer.Cur[1].Codepoint;
    if not IsV(V) then Exit(False);
    Result := True;
    T := 0;
    TIndex := 0;
    Count := 2;
    { a third one, if it can be at the end }
    if (Buffer.Idx + 2 < Buffer.Len) and IsT(Buffer.Cur[2].Codepoint) then
    begin
      T := Buffer.Cur[2].Codepoint;
      TIndex := T - kTBase;
      Count := 3;
    end;
    Buffer.UnsafeToBreak(Buffer.Idx, Buffer.Idx + Count);
    { all of them are among those that whole syllables are made of }
    if (L < kLBase + kLCount) and (V >= kVBase) and (V < kVBase + kVCount) and ((T = 0) or IsModernT(T)) then
    begin
      S := kSBase + (L - kLBase) * kNCount + (V - kVBase) * kTCount + LongWord(TIndex);
      if Font.HasGlyph(S) then
      begin
        { the font has it as one character }
        Buffer.ReplaceGlyphs(Count, 1, @S);
        End_ := Start + 1;
        Exit;
      end;
    end;
    { otherwise they stay letters, each with the shape for its place }
    Buffer.Cur[0].ShaperAuxiliary := kLeading;
    { the vowel }
    Buffer.NextGlyph;
    Buffer.Cur[0].ShaperAuxiliary := kVowel;
    Buffer.NextGlyph;
    { not every syllable has a third letter }
    if T <> 0 then
    begin
      Buffer.Cur[0].ShaperAuxiliary := kTrailing;
      Buffer.NextGlyph;
    end;
    End_ := Start + Count;
    { all letters of a syllable are one cluster }
    if Buffer.Successful then Buffer.MergeOutGraphemeClusters(Start, End_);
  end;

  { a syllable that is one character. False: it stays as it is }
  function Syllable(S: LongWord): Boolean;
  var HasGlyph, HasT: Boolean; NIndex, TIndex: LongWord; NewS: LongWord; Parts: array[0..2] of LongWord; Count: LongInt;
  begin
    Result := False;
    { not one of the whole syllables }
    if (S < kSBase) or (S >= kSBase + kSCount) then Exit;
    HasGlyph := Font.HasGlyph(S);
    { which letters it is made of is in its number }
    NIndex := (S - kSBase) mod kNCount;
    TIndex := NIndex mod kTCount;
    { it has no letter at its end, but one follows }
    HasT := (TIndex = 0) and (Buffer.Idx + 1 < Buffer.Len) and IsT(Buffer.Cur[1].Codepoint);
    if HasT and IsModernT(Buffer.Cur[1].Codepoint) then
    begin
      NewS := S + Buffer.Cur[1].Codepoint - kTBase;
      { the font has it with that letter, too }
      if Font.HasGlyph(NewS) then
      begin
        Buffer.ReplaceGlyphs(2, 1, @NewS);
        End_ := Start + 1;
        Exit(True);
      end;
      Buffer.UnsafeToBreak(Buffer.Idx, Buffer.Idx + 2);
    end;
    { the font doesn't have it, or it has to join with what follows }
    if not HasGlyph or HasT then
    begin
      Parts[0] := kLBase + (S - kSBase) div kNCount;
      Parts[1] := kVBase + NIndex div kTCount;
      Parts[2] := kTBase + TIndex;
      { only if the font has all of the letters }
      if Font.HasGlyph(Parts[0]) and Font.HasGlyph(Parts[1]) and ((TIndex = 0) or Font.HasGlyph(Parts[2])) then
      begin
        Count := 2;
        if TIndex <> 0 then Count := 3;
        Buffer.ReplaceGlyphs(1, Count, @Parts);
        { the letter that follows, for which the syllable was taken apart }
        if HasGlyph and (TIndex = 0) then
        begin
          Buffer.NextGlyph;
          Inc(Count);
        end;
        Result := True;
        if not Buffer.Successful then Exit;
        End_ := Start + Count;
        { the three places }
        Buffer.OutInfo[Start].ShaperAuxiliary := kLeading;
        Buffer.OutInfo[Start + 1].ShaperAuxiliary := kVowel;
        if Count = 3 then Buffer.OutInfo[Start + 2].ShaperAuxiliary := kTrailing;
        Buffer.MergeOutGraphemeClusters(Start, End_);
        Exit;
      end;
      { the letter that follows could change it }
      if HasT then Buffer.UnsafeToBreak(Buffer.Idx, Buffer.Idx + 2);
    end;
    { a syllable with a glyph stays as it is }
    if HasGlyph then End_ := Start + 1;
  end;

var C: LongWord;
begin
  { all of it is written anew }
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  Start := 0;
  End_ := 0;
  { one syllable or letter after the other }
  while (Buffer.Idx < Buffer.Len) and Buffer.Successful do
  begin
    C := Buffer.Cur[0].Codepoint;
    { the two tone marks }
    if (C = $302E) or (C = $302F) then
    begin
      Tone(C);
      Continue;
    end;
    { where a mark for the tone would go to }
    Start := Buffer.OutLen;
    if not Letters(C) and not Syllable(C) then Buffer.NextGlyph;
  end;
  Buffer.Sync;
end;

{ the masks from the numbers above }
procedure THbHangulShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do
    { the feature for the place that the letter has }
    Buffer.Info[I].Mask := Buffer.Info[I].Mask or FMasks[Buffer.Info[I].ShaperAuxiliary];
end;

class function THbHangulShaper.Normalization: THbNormalization;
begin
  Result := kHbNoNormalization;
end;

class function THbHangulShaper.ZeroWidthMarks: THbZeroWidthMarks;
begin
  Result := kHbNoZeroWidthMarks;
end;

end.
