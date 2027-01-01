{ harfbuzz.shaper_syllabic - what the shapers have in common that go by
  syllables. After HarfBuzz d639197ed529's src/hb-ot-shaper-syllabic.cc,
  hb-ot-shaper-vowel-constraints.cc and the ends of its syllable machines, which
  Chromium 150 has. Copyright 2011-2021 Google, Inc. Pascal version copyright (c)
  2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt.

  What is different here:
  - One function runs all the machines, and they are tables with a row for each
    state. }
unit harfbuzz.shaper_syllabic;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper;

const
  { for features to which joiners matter }
  kHbManualJoiners = [kHbManualZwnj, kHbManualZwj];
  kHbNoPosition = 0;

type
  { for each category a column of Moves, and the last one for those that are
    greater; for each state a row of it with the next states and in Ends the kind
    of syllable. 255: there is none }
  THbSyllableMachine = record
    Columns, Moves, Ends: PByte;
    LastCategory, ColumnCount: LongInt;
    { of a syllable that lacks its letter }
    BrokenKind: Byte;
  end;

  { those of a feature, for asking what it would do }
  THbFeatureLookups = record
    Lookups: TArray<LongInt>;
    ZeroContext: Boolean;
    procedure Init(Map: THbMap; Tag: THbTag; AZeroContext: Boolean);
    function WouldSubstitute(Face: THbFace; const Glyphs: array of LongWord): Boolean;
  end;

  THbSyllabicShaper = class(THbShaper)
  public
    class function Normalization: THbNormalization; override;
    class function FallbackPosition: Boolean; override;
    { a mark stays apart from another mark }
    function Compose(A, B: LongWord; out AB: LongWord): Boolean; override;
  end;

{ divides the glyphs by their ShaperCategory. The syllable of each is its number, from 1 to 15 and again, and below it
  four bits for its kind }
procedure HbFindSyllables(Buffer: THarfBuzzBuffer; const Machine: THbSyllableMachine);
{ the same, but only looks at the glyphs with these numbers. The others belong to the one before them }
procedure HbFindSyllablesOf(Buffer: THarfBuzzBuffer; const Machine: THbSyllableMachine; const Indices: TArray<LongInt>);
{ a circle where a syllable lacks its letter, but after a RephaCategory; -1: there is none. True: there was one }
function HbInsertDottedCircles(Font: THbFont; Buffer: THarfBuzzBuffer; BrokenKind, CircleCategory: Byte;
  RephaCategory: LongInt = -1; CirclePosition: Byte = kHbNoPosition): Boolean;
{ and one between vowels that look like another one if they are together }
procedure HbApplyVowelConstraints(Buffer: THarfBuzzBuffer);
{ takes one out and puts it in so that it is number NewIndex }
procedure HbMoveGlyph(Info: PHbGlyphInfo; Index, NewIndex: LongInt);

implementation

uses icu.uchar, harfbuzz.apply;

{$I harfbuzz.vowel_constraints_data.inc}

const
  kNone = 255;
  kDottedCircle = $25CC;

procedure HbMoveGlyph(Info: PHbGlyphInfo; Index, NewIndex: LongInt);
var T: THbGlyphInfo;
begin
  if Index = NewIndex then Exit;
  { out, the others make room, and in again }
  T := Info[Index];
  if Index < NewIndex then Move(Info[Index + 1], Info[Index], (NewIndex - Index) * SizeOf(THbGlyphInfo))
  else Move(Info[NewIndex], Info[NewIndex + 1], (Index - NewIndex) * SizeOf(THbGlyphInfo));
  Info[NewIndex] := T;
end;

{ THbFeatureLookups }

procedure THbFeatureLookups.Init(Map: THbMap; Tag: THbTag; AZeroContext: Boolean);
begin
  Lookups := Map.StageLookups(Tag);
  ZeroContext := AZeroContext;
end;

{ one lookup that would do it is enough }
function THbFeatureLookups.WouldSubstitute(Face: THbFace; const Glyphs: array of LongWord): Boolean;
var L: LongInt;
begin
  for L in Lookups do
    if HbWouldSubstitute(Face, L, Glyphs, ZeroContext) then Exit(True);
  Result := False;
end;

{ THbSyllabicShaper }

class function THbSyllabicShaper.Normalization: THbNormalization;
begin
  Result := kHbComposedDiacriticsNoShortCircuit;
end;

class function THbSyllabicShaper.FallbackPosition: Boolean;
begin
  Result := False;
end;

function THbSyllabicShaper.Compose(A, B: LongWord; out AB: LongWord): Boolean;
begin
  { two marks may look like one, but fonts expect them apart }
  Result := not IsMarkCategory(u_charType(A)) and HbCompose(A, B, AB);
end;

{ follows the machine to find the longest syllable from each place }
procedure FindSyllables(Buffer: THarfBuzzBuffer; const Machine: THbSyllableMachine; Indices: PLongInt;
  Count: LongInt);
var I, J, Start, End_, From, To_, State, Category: LongInt; Kind, Serial: Byte;

  { the number in the buffer. Indices leaves some out }
  function IndexOf(N: LongInt): LongInt; inline;
  begin
    if N >= Count then Result := Buffer.Len
    else if Indices = nil then Result := N
    else Result := Indices[N];
  end;

begin
  Serial := 1;
  { Start is where the next syllable begins }
  Start := 0;
  while Start < Count do
  begin
    { the longest that is a syllable }
    State := 0;
    End_ := Start + 1;
    Kind := kNone;
    I := Start;
    { as far as anything can still become of it }
    while I < Count do
    begin
      Category := Buffer.Info[IndexOf(I)].ShaperCategory;
      { the last column is for all that the machine doesn't know }
      if Category > Machine.LastCategory then Category := Machine.LastCategory;
      State := Machine.Moves[State * Machine.ColumnCount + Machine.Columns[Category]];
      if State = kNone then Break;
      Inc(I);
      { this is a syllable already, but a longer one may follow }
      if Machine.Ends[State] <> kNone then
      begin
        Kind := Machine.Ends[State];
        End_ := I;
      end;
    end;
    Assert(Kind <> kNone);
    From := IndexOf(Start);
    To_ := IndexOf(End_);
    { the number in the upper bits, the kind in the lower ones }
    for J := From to To_ - 1 do Buffer.Info[J].Syllable := Serial shl 4 or Kind;
    if Kind = Machine.BrokenKind then Include(Buffer.Scratch, kHbHasBrokenSyllable);
    { it has only four bits, and neighbours must differ }
    Inc(Serial);
    { 0 is for none }
    if Serial = 16 then Serial := 1;
    Start := End_;
  end;
end;

{ for all characters }
procedure HbFindSyllables(Buffer: THarfBuzzBuffer; const Machine: THbSyllableMachine);
begin
  FindSyllables(Buffer, Machine, nil, Buffer.Len);
end;

{ only for those in Indices }
procedure HbFindSyllablesOf(Buffer: THarfBuzzBuffer; const Machine: THbSyllableMachine; const Indices: TArray<LongInt>);
var I: LongInt;
begin
  { those that are left out }
  for I := 0 to Buffer.Len - 1 do Buffer.Info[I].Syllable := 0;
  if Indices <> nil then FindSyllables(Buffer, Machine, @Indices[0], Length(Indices));
end;

function HbInsertDottedCircles(Font: THbFont; Buffer: THarfBuzzBuffer; BrokenKind, CircleCategory: Byte;
  RephaCategory: LongInt; CirclePosition: Byte): Boolean;
var Glyph: LongWord; Circle: THbGlyphInfo; Last, Syllable: Byte;
begin
  if (kHbDoNotInsertDottedCircle in Buffer.Flags) or not (kHbHasBrokenSyllable in Buffer.Scratch) or
    not Font.NominalGlyph(kDottedCircle, Glyph) then Exit(False);
  Circle := Default(THbGlyphInfo);
  { that is what HarfBuzz's 0 is, so that a vowel after it is at the start of a word }
  Circle.SetCategory(Ord(TCharCategory.ControlChar));
  Circle.Codepoint := Glyph;
  Circle.ShaperCategory := CircleCategory;
  Circle.ShaperAuxiliary := CirclePosition;
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  Last := 0;
  while (Buffer.Idx < Buffer.Len) and Buffer.Successful do
  begin
    Syllable := Buffer.Cur[0].Syllable;
    { once for each syllable }
    if (Last <> Syllable) and (Syllable and $F = BrokenKind) then
    begin
      Last := Syllable;
      Circle.Cluster := Buffer.Cur[0].Cluster;
      Circle.Mask := Buffer.Cur[0].Mask;
      Circle.Syllable := Syllable;
      if RephaCategory >= 0 then
        { the circle goes after the reph }
        while (Buffer.Idx < Buffer.Len) and Buffer.Successful and (Buffer.Cur[0].Syllable = Last) and
          (Buffer.Cur[0].ShaperCategory = RephaCategory) do Buffer.NextGlyph;
      Buffer.OutputInfo(Circle);
    end
    { all others stay }
    else Buffer.NextGlyph;
  end;
  Buffer.Sync;
  Result := True;
end;

{ vowels that must not follow each other get a circle in between }
procedure HbApplyVowelConstraints(Buffer: THarfBuzzBuffer);
var I, First, Last: LongInt; C, Next: LongWord;
begin
  if kHbDoNotInsertDottedCircle in Buffer.Flags then Exit;
  { the scripts for which that is known }
  First := 0;
  { only some scripts have such vowels }
  while (First <= High(kVowelConstraints)) and (kVowelConstraints[First, 0] <> Buffer.Script) do Inc(First);
  if First > High(kVowelConstraints) then Exit;
  Last := First;
  { all rows of the script }
  while (Last < High(kVowelConstraints)) and (kVowelConstraints[Last + 1, 0] = Buffer.Script) do Inc(Last);
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  while (Buffer.Idx + 1 < Buffer.Len) and Buffer.Successful do
  begin
    C := Buffer.Cur[0].Codepoint;
    Next := Buffer.Cur[1].Codepoint;
    Buffer.NextGlyph;
    for I := First to Last do
      if (kVowelConstraints[I, 1] = C) and (kVowelConstraints[I, 2] = Next) then
      begin
        { some of them are three characters }
        if kVowelConstraints[I, 3] <> 0 then
        begin
          if (Buffer.Idx + 1 >= Buffer.Len) or (Buffer.Cur[1].Codepoint <> kVowelConstraints[I, 3]) then Continue;
          Buffer.NextGlyph;
        end;
        Buffer.OutputGlyph(kDottedCircle);
        { it begins a character of its own }
        Buffer.OutInfo[Buffer.OutLen - 1].ClearContinuation;
        Buffer.NextGlyph;
        Break;
      end;
  end;
  Buffer.Sync;
end;

end.
