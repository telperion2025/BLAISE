{ harfbuzz.normalize - chooses between a letter with its accent as one character
  or as two, by what the font has, and puts accents in order. After HarfBuzz
  d639197ed529's src/hb-ot-shape-normalize.cc, which Chromium 150 has. Copyright
  2011-2012 Google, Inc. Pascal version copyright (c) 2026 Andrew Christison. MIT
  licence, see licences/harfbuzz.txt. }
unit harfbuzz.normalize;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses harfbuzz.buffer, harfbuzz.layout, harfbuzz.shaper;

{ and finds the glyph of every character, in NormalizerGlyph }
procedure HbNormalize(Shaper: THbShaper; Buffer: THarfBuzzBuffer; Font: THbFont);

implementation

uses harfbuzz.unicode;

{ what all the steps need }
type
  TNormalizer = record
    Shaper: THbShaper;
    Buffer: THarfBuzzBuffer;
    Font: THbFont;
    procedure SetGlyph;
    procedure OutputChar(C, Glyph: LongWord);
    procedure NextChar(Glyph: LongWord);
    { the parts that the font has, or 0 }
    function Decompose(Shortest: Boolean; AB: LongWord): LongInt;
    { one character }
    procedure DecomposeCurrent(Shortest: Boolean);
    { a letter with a sign that chooses a form }
    procedure VariationSelectorCluster(End_: LongInt);
    { a letter with its marks }
    procedure DecomposeCluster(End_: LongInt; Shortest: Boolean);
    { marks in the order of their classes }
    procedure Reorder;
    { letters and marks together, where the font has a glyph for it }
    procedure Compose;
  end;

procedure TNormalizer.SetGlyph;
var Glyph: LongWord;
begin
  { 0: the font doesn't have it }
  if not Font.NominalGlyph(Buffer.Cur[0].Codepoint, Glyph) then Glyph := 0;
  Buffer.Cur[0].NormalizerGlyph := Glyph;
end;

{ a new character, with its properties }
procedure TNormalizer.OutputChar(C, Glyph: LongWord);
begin
  Buffer.Cur[0].NormalizerGlyph := Glyph;
  if Buffer.OutputGlyph(C) then Buffer.SetUnicodeProps(Buffer.OutInfo[Buffer.OutLen - 1]);
end;

{ the same character goes on }
procedure TNormalizer.NextChar(Glyph: LongWord);
begin
  Buffer.Cur[0].NormalizerGlyph := Glyph;
  Buffer.NextGlyph;
end;

{ how many characters AB has become; 0: the font doesn't have them }
function TNormalizer.Decompose(Shortest: Boolean; AB: LongWord): LongInt;
var A, B, AGlyph, BGlyph: LongWord; HasA: Boolean;
begin
  BGlyph := 0;
  { it has no parts, or the font doesn't have the second one }
  if not Shaper.Decompose(AB, A, B) or ((B <> 0) and not Font.NominalGlyph(B, BGlyph)) then Exit(0);
  HasA := Font.NominalGlyph(A, AGlyph);
  Result := 0;
  { the first part may have parts itself }
  if not (Shortest and HasA) then Result := Decompose(Shortest, A);
  if Result = 0 then
  begin
    { the font has neither the letter nor its parts }
    if not HasA then Exit;
    { the first part is enough, as it has no second one }
    OutputChar(A, AGlyph);
    Result := 1;
  end;
  { the mark }
  if B <> 0 then
  begin
    OutputChar(B, BGlyph);
    Inc(Result);
  end;
end;

{ one character: as it is, in parts, or something like it }
procedure TNormalizer.DecomposeCurrent(Shortest: Boolean);
var U, Glyph, SpaceGlyph: LongWord; Space: THbSpace;
begin
  U := Buffer.Cur[0].Codepoint;
  { as it is, if the font has it }
  if Shortest and Font.NominalGlyph(U, Glyph) then
  begin
    NextChar(Glyph);
    Exit;
  end;
  { what it is made of has been written, so the character itself goes }
  if Decompose(Shortest, U) > 0 then
  begin
    Buffer.SkipGlyph;
    Exit;
  end;
  { taken apart it would be more than the font has }
  if not Shortest and Font.NominalGlyph(U, Glyph) then
  begin
    NextChar(Glyph);
    Exit;
  end;
  if Buffer.Cur[0].IsUnicodeSpace then
  begin
    { a space of another width than usual }
    Space := SpaceFallbackType(U);
    if Space <> kNotSpace then
    begin
      { the usual space, or what is shown for nothing }
      if not Font.NominalGlyph(32, SpaceGlyph) then SpaceGlyph := Buffer.Invisible;
      if SpaceGlyph <> 0 then
      begin
        Buffer.Cur[0].SetSpaceFallback(Space);
        NextChar(SpaceGlyph);
        Include(Buffer.Scratch, kHbHasSpaceFallback);
        Exit;
      end;
    end;
  end;
  { a hyphen at which no line ends }
  if (U = $2011) and Font.NominalGlyph($2010, Glyph) then
  begin
    NextChar(Glyph);
    Exit;
  end;
  { the font has nothing for it }
  NextChar(Buffer.NotFound);
end;

procedure TNormalizer.VariationSelectorCluster(End_: LongInt);
var C, Glyph: LongWord;
begin
  while (Buffer.Idx < End_ - 1) and Buffer.Successful do
    if IsVariationSelector(Buffer.Cur[1].Codepoint) then
    begin
      { the font has a glyph for the two together }
      if Font.VariationGlyph(Buffer.Cur[0].Codepoint, Buffer.Cur[1].Codepoint, Glyph) then
      begin
        C := Buffer.Cur[0].Codepoint;
        Buffer.Cur[0].NormalizerGlyph := Glyph;
        { both characters become one }
        Buffer.ReplaceGlyphs(2, 1, @C);
      end
      else begin
        { left to GSUB }
        SetGlyph;
        Buffer.NextGlyph;
        Include(Buffer.Scratch, kHbHasVariationSelectorFallback);
        Buffer.Cur[0].SetVariationSelector(True);
        if Buffer.NotFoundVariationSelector <> $FFFFFFFF then Buffer.Cur[0].ClearDefaultIgnorable;
        SetGlyph;
        Buffer.NextGlyph;
      end;
      { only the first selector counts }
      while (Buffer.Idx < End_) and Buffer.Successful and IsVariationSelector(Buffer.Cur[0].Codepoint) do
      begin
        SetGlyph;
        Buffer.NextGlyph;
      end;
    end
    else begin
      SetGlyph;
      Buffer.NextGlyph;
    end;
  { the last one has nothing after it }
  if Buffer.Idx < End_ then
  begin
    SetGlyph;
    Buffer.NextGlyph;
  end;
end;

procedure TNormalizer.DecomposeCluster(End_: LongInt; Shortest: Boolean);
var I: LongInt;
begin
  for I := Buffer.Idx to End_ - 1 do
    { with a selector nothing is taken apart }
    if IsVariationSelector(Buffer.Info[I].Codepoint) then
    begin
      VariationSelectorCluster(End_);
      Exit;
    end;
  while (Buffer.Idx < End_) and Buffer.Successful do DecomposeCurrent(Shortest);
end;

function CompareCombiningClass(const A, B: THbGlyphInfo): LongInt;
begin
  Result := LongInt(A.CombiningClass) - LongInt(B.CombiningClass);
end;

{ marks one after another by their classes }
procedure TNormalizer.Reorder;
var I, End_: LongInt;
begin
  I := 0;
  while I < Buffer.Len do
  begin
    { a letter, or a mark that keeps its place }
    if Buffer.Info[I].CombiningClass = 0 then
    begin
      Inc(I);
      Continue;
    end;
    End_ := I + 1;
    while (End_ < Buffer.Len) and (Buffer.Info[End_].CombiningClass <> 0) do Inc(End_);
    { with that many it would take too long }
    if End_ - I <= kHbMaxCombiningMarks then
    begin
      { those of the same class stay in their order }
      Buffer.Sort(I, End_, CompareCombiningClass);
      { the shaper for the script has the last word }
      Shaper.ReorderMarks(Buffer, I, End_);
    end;
    { behind this group }
    I := End_ + 1;
  end;
end;

{ the third step }
procedure TNormalizer.Compose;
var Count, Starter: LongInt; Composed, Glyph: LongWord;
begin
  { it is read and written again }
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  Count := Buffer.Len;
  Starter := 0;
  Buffer.NextGlyph;
  { is there a glyph for the last letter with this mark in it }
  while Buffer.Idx < Count do
  begin
    { a mark goes into the letter before it if nothing between them stands in its way }
    if Buffer.Cur[0].IsUnicodeMark and ((Starter = Buffer.OutLen - 1) or
      (Buffer.OutInfo[Buffer.OutLen - 1].CombiningClass < Buffer.Cur[0].CombiningClass)) and
      Shaper.Compose(Buffer.OutInfo[Starter].Codepoint, Buffer.Cur[0].Codepoint, Composed) and
      Font.NominalGlyph(Composed, Glyph) then
    begin
      { the mark is written first, and then taken into the letter }
      if not Buffer.NextGlyph then Break;
      Buffer.MergeOutClusters(Starter, Buffer.OutLen);
      Dec(Buffer.OutLen);
      Buffer.OutInfo[Starter].Codepoint := Composed;
      Buffer.OutInfo[Starter].NormalizerGlyph := Glyph;
      Buffer.SetUnicodeProps(Buffer.OutInfo[Starter]);
      Continue;
    end;
    if not Buffer.NextGlyph then Break;
    { a new letter, which the next marks may go into }
    if Buffer.OutInfo[Buffer.OutLen - 1].CombiningClass = 0 then Starter := Buffer.OutLen - 1;
  end;
  { what was written is the text }
  Buffer.Sync;
end;

{ three steps: apart, in order, and together again }
procedure HbNormalize(Shaper: THbShaper; Buffer: THarfBuzzBuffer; Font: THbFont);
var
  N: TNormalizer; Mode: THbNormalization; Always, Might, AllSimple: Boolean; Count, End_, I: LongInt; Glyph: LongWord;
begin
  if Buffer.Len = 0 then Exit;
  N.Shaper := Shaper;
  N.Buffer := Buffer;
  N.Font := Font;
  { the script says which form it likes }
  Mode := Shaper.Normalization;
  { some shapers need all of it taken apart, others as little as may be }
  Always := Mode = kHbNoNormalization;
  Might := Always or (Mode = kHbComposedDiacritics);
  AllSimple := True;

  { first everything is taken apart, as far as the font has the parts }
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  Count := Buffer.Len;
  repeat
    { up to the next mark }
    End_ := Buffer.Idx + 1;
    while (End_ < Count) and not Buffer.Info[End_].IsUnicodeMark do Inc(End_);
    { the last one belongs to the mark }
    if End_ < Count then Dec(End_);
    { most text is like this, so it is quick }
    if Might then
      while (Buffer.Idx < End_) and Font.NominalGlyph(Buffer.Cur[0].Codepoint, Glyph) do
      begin
        Buffer.Cur[0].NormalizerGlyph := Glyph;
        if not Buffer.NextGlyph then Break;
      end;
    while (Buffer.Idx < End_) and Buffer.Successful do N.DecomposeCurrent(Might);
    { there is no mark at all }
    if (Buffer.Idx = Count) or not Buffer.Successful then Break;
    AllSimple := False;
    { a letter with all its marks }
    End_ := Buffer.Idx + 1;
    while (End_ < Count) and Buffer.Info[End_].IsUnicodeMark do Inc(End_);
    N.DecomposeCluster(End_, Always);
  until (Buffer.Idx >= Count) or not Buffer.Successful;
  Buffer.Sync;

  { only marks can be in the wrong order }
  if not AllSimple then N.Reorder;
  { a grapheme joiner between marks that would have been put in another order without it stays hidden }
  if kHbHasCgj in Buffer.Scratch then
    for I := 1 to Buffer.Len - 2 do
      if (Buffer.Info[I].Codepoint = $034F) and ((Buffer.Info[I + 1].CombiningClass = 0) or
        (Buffer.Info[I - 1].CombiningClass <= Buffer.Info[I + 1].CombiningClass)) then Buffer.Info[I].Unhide;
  if not AllSimple and Buffer.Successful and (Mode in [kHbComposedDiacritics, kHbComposedDiacriticsNoShortCircuit]) then
    N.Compose;
end;

end.
