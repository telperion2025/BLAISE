{ harfbuzz.shaper_thai - Thai and Lao: the vowel sara am, and shapes from the
  private use area for old fonts. After HarfBuzz d639197ed529's src/hb-ot-
  shaper-thai.cc, which Chromium 150 has. Copyright 2010-2012 Google, Inc.
  Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt. }
unit harfbuzz.shaper_thai;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.buffer, harfbuzz.layout, harfbuzz.shaper;

type
  { most fonts do it by their own rules. Old ones have glyphs under private
    numbers }
  THbThaiShaper = class(THbShaper)
  private
    { for those old fonts }
    procedure ShapeWithPrivateUse(Buffer: THarfBuzzBuffer; Font: THbFont);
  public
    { the vowel am is taken apart }
    procedure PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    class function FallbackPosition: Boolean; override;
  end;

implementation

uses icu.uchar, harfbuzz.shaper_syllabic;

type
  { with a part above, a part below that can go, a part below that stays, and none of them }
  TConsonant = (kPlain, kAscender, kRemovableDescender, kStrictDescender, kNoConsonant);
  TMark = (kAboveVowel, kBelowVowel, kTone, kNoMark);
  TAction = (
    kNothing,
    { the mark goes down, to the left, or both; or the letter loses its descender }
    kDown, kLeft, kDownLeft, kRemoveDescender);
  TEdge = record
    Action: TAction;
    Next: Byte;
  end;
  TShape = record
    C: Word;
    { in fonts made for Windows, and for the Mac }
    Windows, Mac: Word;
  end;

const
  { the script by its four letters }
  kThai = $54686169;
  { where to begin after each kind of consonant }
  kAboveStart: array[TConsonant] of Byte = (0, 1, 0, 0, 3);
  { what happens to a mark above, and in which state it goes on }
  kAbove: array[0..3, kAboveVowel..kTone] of TEdge = (
    ((Action: kNothing; Next: 3), (Action: kNothing; Next: 0), (Action: kDown; Next: 3)),
    ((Action: kLeft; Next: 2), (Action: kNothing; Next: 1), (Action: kDownLeft; Next: 2)),
    ((Action: kNothing; Next: 3), (Action: kNothing; Next: 2), (Action: kLeft; Next: 3)),
    ((Action: kNothing; Next: 3), (Action: kNothing; Next: 3), (Action: kNothing; Next: 3)));
  { the same for what is below }
  kBelowStart: array[TConsonant] of Byte = (0, 0, 1, 2, 2);
  kBelow: array[0..2, kAboveVowel..kTone] of TEdge = (
    ((Action: kNothing; Next: 0), (Action: kNothing; Next: 2), (Action: kNothing; Next: 0)),
    ((Action: kNothing; Next: 1), (Action: kRemoveDescender; Next: 2), (Action: kNothing; Next: 1)),
    ((Action: kNothing; Next: 2), (Action: kDown; Next: 2), (Action: kNothing; Next: 2)));

  { marks lower down, for letters without a stem to the top }
  kDownShapes: array[0..7] of TShape = ((C: $0E48; Windows: $F70A; Mac: $F88B), (C: $0E49; Windows: $F70B; Mac: $F88E),
    (C: $0E4A; Windows: $F70C; Mac: $F891), (C: $0E4B; Windows: $F70D; Mac: $F894),
    (C: $0E4C; Windows: $F70E; Mac: $F897), (C: $0E38; Windows: $F718; Mac: $F89B),
    (C: $0E39; Windows: $F719; Mac: $F89C), (C: $0E3A; Windows: $F71A; Mac: $F89D));
  { lower and to the left }
  kDownLeftShapes: array[0..4] of TShape = ((C: $0E48; Windows: $F705; Mac: $F88C),
    (C: $0E49; Windows: $F706; Mac: $F88F), (C: $0E4A; Windows: $F707; Mac: $F892),
    (C: $0E4B; Windows: $F708; Mac: $F895), (C: $0E4C; Windows: $F709; Mac: $F898));
  { to the left, for letters with a stem }
  kLeftShapes: array[0..11] of TShape = ((C: $0E48; Windows: $F713; Mac: $F88A), (C: $0E49; Windows: $F714; Mac: $F88D),
    (C: $0E4A; Windows: $F715; Mac: $F890), (C: $0E4B; Windows: $F716; Mac: $F893),
    (C: $0E4C; Windows: $F717; Mac: $F896), (C: $0E31; Windows: $F710; Mac: $F884),
    (C: $0E34; Windows: $F701; Mac: $F885), (C: $0E35; Windows: $F702; Mac: $F886),
    (C: $0E36; Windows: $F703; Mac: $F887), (C: $0E37; Windows: $F704; Mac: $F888),
    (C: $0E47; Windows: $F712; Mac: $F889), (C: $0E4D; Windows: $F711; Mac: $F899));
  { two letters that lose the part below the line }
  kRemoveDescenderShapes: array[0..1] of TShape = ((C: $0E0D; Windows: $F70F; Mac: $F89A),
    (C: $0E10; Windows: $F700; Mac: $F89E));

{ what is special about the shape of a consonant }
function ConsonantOf(C: LongWord): TConsonant;
begin
  case C of
    { a long stem at the top right }
    $0E1B, $0E1D, $0E1F: Result := kAscender;
    { a part below that can go }
    $0E0D, $0E10: Result := kRemovableDescender;
    $0E0E, $0E0F: Result := kStrictDescender;
    $0E01..$0E0C, $0E11..$0E1A, $0E1C, $0E1E, $0E20..$0E2E: Result := kPlain;
  else
    Result := kNoConsonant;
  end;
end;

{ above, below, or a tone }
function MarkOf(C: LongWord): TMark;
begin
  case C of
    $0E31, $0E34..$0E37, $0E47, $0E4D, $0E4E: Result := kAboveVowel;
    $0E38..$0E3A: Result := kBelowVowel;
    $0E48..$0E4C: Result := kTone;
  else
    Result := kNoMark;
  end;
end;

{ the glyph for a mark that has to move, or the same again }
function PrivateShape(C: LongWord; Action: TAction; Font: THbFont): LongWord;

  procedure Find(const Shapes: array of TShape);
  var I: LongInt;
  begin
    { not all of them have another shape }
    for I := 0 to High(Shapes) do
      if Shapes[I].C = C then
      begin
        { whichever the font has }
        if Font.HasGlyph(Shapes[I].Windows) then PrivateShape := Shapes[I].Windows
        else if Font.HasGlyph(Shapes[I].Mac) then PrivateShape := Shapes[I].Mac;
        Exit;
      end;
  end;

begin
  Result := C;
  { a table for each action }
  case Action of
    kDown: Find(kDownShapes);
    kLeft: Find(kLeftShapes);
    kDownLeft: Find(kDownLeftShapes);
    kRemoveDescender: Find(kRemoveDescenderShapes);
  end;
end;

{ goes through the text with two states: one above and one below the letter }
procedure THbThaiShaper.ShapeWithPrivateUse(Buffer: THarfBuzzBuffer; Font: THbFont);
var I, Base, Glyph: LongInt; Above, Below: Byte; Mark: TMark; Consonant: TConsonant; Action: TAction;
begin
  Above := kAboveStart[kNoConsonant];
  Below := kBelowStart[kNoConsonant];
  Base := 0;
  { marks change the state, and a consonant begins anew }
  for I := 0 to Buffer.Len - 1 do
  begin
    Mark := MarkOf(Buffer.Info[I].Codepoint);
    { a letter, so it begins again for the marks that follow }
    if Mark = kNoMark then
    begin
      Consonant := ConsonantOf(Buffer.Info[I].Codepoint);
      Above := kAboveStart[Consonant];
      Below := kBelowStart[Consonant];
      Base := I;
      Continue;
    end;
    { first by what is above the letter, and then by what is below }
    Action := kAbove[Above, Mark].Action;
    if Action = kNothing then Action := kBelow[Below, Mark].Action;
    Above := kAbove[Above, Mark].Next;
    Below := kBelow[Below, Mark].Next;
    Buffer.UnsafeToBreak(Base, I);
    { only this one changes the letter instead of the mark }
    if Action = kRemoveDescender then Glyph := Base else Glyph := I;
    Buffer.Info[Glyph].Codepoint := PrivateShape(Buffer.Info[Glyph].Codepoint, Action, Font);
  end;
end;

{ in Thai, or in Lao, whose characters are $80 further on }
function IsAboveBaseMark(C: LongWord): Boolean;
begin
  case C and not $80 of
    $0E31, $0E34..$0E37, $0E3B, $0E47..$0E4E: Result := True;
  else
    Result := False;
  end;
end;

{ Sara am is taken apart into a circle, which goes under tone marks, and sara aa }
procedure THbThaiShaper.PreprocessText(Buffer: THarfBuzzBuffer; Font: THbFont);
var C: LongWord; Start, End_: LongInt;
begin
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  while Buffer.Idx < Buffer.Len do
  begin
    C := Buffer.Cur[0].Codepoint;
    { not sara am, in either script }
    if C and not $80 <> $0E33 then
    begin
      if not Buffer.NextGlyph then Break;
      Continue;
    end;
    { the circle, and then the vowel after it }
    Buffer.OutputGlyph(C - $0E33 + $0E4D);
    Buffer.SetContinuation(Buffer.OutInfo[Buffer.OutLen - 1]);
    { sara aa is right before sara am }
    if not Buffer.ReplaceGlyph(C - 1) then Break;
    End_ := Buffer.OutLen;
    Buffer.OutInfo[End_ - 2].SetCategory(Ord(TCharCategory.NonSpacingMark));
    Start := End_ - 2;
    { back over the tone marks and vowels above the letter }
    while (Start > 0) and IsAboveBaseMark(Buffer.OutInfo[Start - 1].Codepoint) do Dec(Start);
    if Start + 2 < End_ then
    begin
      Buffer.MergeOutClusters(Start, End_);
      HbMoveGlyph(Buffer.OutInfo, End_ - 2, Start);
    end;
    if Start > 0 then Buffer.MergeOutGraphemeClusters(Start - 1, End_);
  end;
  Buffer.Sync;
  { only fonts without rules need the other shapes }
  if (Plan.Properties.Script = kThai) and not Plan.Map.FoundScript[kHbGsub] then ShapeWithPrivateUse(Buffer, Font);
end;

class function THbThaiShaper.FallbackPosition: Boolean;
begin
  Result := False;
end;

end.
