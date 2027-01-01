{ harfbuzz.shaper_arabic - Arabic and other scripts whose letters join, so
  that their shape depends on their neighbours. After HarfBuzz d639197ed529's
  src/hb-ot-shaper-arabic.cc and -arabic-fallback.hh, which Chromium 150 has.
  Copyright 2010-2012 Google, Inc. Pascal version copyright (c) 2026
  Andrew Christison. MIT licence, see licences/harfbuzz.txt. }
unit harfbuzz.shaper_arabic;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.map, harfbuzz.shaper;

type
  { what is done with a letter: the features of the same names, or a tile that
    stays or is repeated until it is as long as a word }
  THbArabicAction = (kHbIsol, kHbFina, kHbFin2, kHbFin3, kHbMedi, kHbMed2, kHbInit, kHbNoAction, kHbFixedTile,
    kHbRepeatedTile);

  { finds the shape of each letter; also for scripts of another shaper }
  THbArabicJoining = class
  private
    FMasks: array[kHbIsol..kHbNoAction] of LongWord;
    procedure Join(Buffer: THarfBuzzBuffer);
  public
    constructor Create(Map: THbMap);
    { leaves its action in ShaperAuxiliary }
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Script: THbScript);
    { whether letters of the script join }
    class function IsFor(Script: THbScript): Boolean;
  end;

  THbArabicShaper = class(THbShaper)
  private type
    TFallbackLookup = record
      { the bytes that Lookup reads }
      Bytes: TArray<Byte>;
      { a lookup that was made here and not in the font }
      Lookup: THbLookup;
      Mask: LongWord;
    end;
  private
    { how the letters join }
    FJoining: THbArabicJoining;
    { False if nothing in the text needs it }
    FHasStretching, FNeedsFallback, FHasFallback: Boolean;
    FFallback: array of TFallbackLookup;
    { notes which glyphs are parts of a sign that can be stretched }
    function RecordStretching(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    { letters in their forms, for old fonts }
    function FallbackShape(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
    procedure CreateFallback(Font: THbFont);
    { puts parts of the sign in again and again until it is wide enough }
    procedure Stretch(Buffer: THarfBuzzBuffer; Font: THbFont);
  public
    destructor Destroy; override;
    { the features in the order that these scripts need }
    procedure CollectFeatures(Builder: THbMapBuilder); override;
    procedure Prepare; override;
    procedure PostprocessGlyphs(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    procedure SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont); override;
    { the marks of Arabic have an order of their own }
    procedure ReorderMarks(Buffer: THarfBuzzBuffer; Start, End_: LongInt); override;
  end;

implementation

uses icu.uchar, skrifa.font_data, harfbuzz.apply;

{$I harfbuzz.shaper_arabic_data.inc}

{ these two need more than the others }
const
  kArabic = $41726162;
  kMongolian = $4D6F6E67;

  { how a letter joins, with two letters of Syriac that are kinds of their own }
  kJoinsRight = 2;
  kTransparent = 6;
  kByCategory = 7;

  kFeatures: array[kHbIsol..kHbInit] of string[4] = ('isol', 'fina', 'fin2', 'fin3', 'medi', 'med2', 'init');
  { what passes a joining on, if Unicode doesn't say it otherwise }
  kTransparentCategories = [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark, TCharCategory.FormatChar];
  { what a word is made of }
  kWordCategories = [TCharCategory.Unassigned, TCharCategory.PrivateUseChar, TCharCategory.ModifierLetter,
    TCharCategory.OtherLetter, TCharCategory.CombiningSpacingMark, TCharCategory.EnclosingMark,
    TCharCategory.NonSpacingMark, TCharCategory.DecimalDigitNumber, TCharCategory.LetterNumber,
    TCharCategory.OtherNumber, TCharCategory.CurrencySymbol, TCharCategory.ModifierSymbol, TCharCategory.MathSymbol,
    TCharCategory.OtherSymbol];
  { those that only Syriac has }
  kSyriacFeatures = [kHbFin2, kHbFin3, kHbMed2];

type
  { what the letter before becomes, and this one }
  TJoin = record
    Previous, Current: THbArabicAction;
    Next: Byte;
  end;

const
  kStates: array[0..6, 0..5] of TJoin = (
    { the letter before doesn't join }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbNoAction; Current: kHbIsol; Next: 1), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbNoAction; Current: kHbIsol; Next: 1), (Previous: kHbNoAction; Current: kHbIsol; Next: 6)),
    { it is one that joins to the right, or alaph alone }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbNoAction; Current: kHbIsol; Next: 1), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbNoAction; Current: kHbFin2; Next: 5), (Previous: kHbNoAction; Current: kHbIsol; Next: 6)),
    { one that joins to both sides, or to the left, alone }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbInit; Current: kHbFina; Next: 1), (Previous: kHbInit; Current: kHbFina; Next: 3),
     (Previous: kHbInit; Current: kHbFina; Next: 4), (Previous: kHbInit; Current: kHbFina; Next: 6)),
    { one that joins to both sides, at an end }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbMedi; Current: kHbFina; Next: 1), (Previous: kHbMedi; Current: kHbFina; Next: 3),
     (Previous: kHbMedi; Current: kHbFina; Next: 4), (Previous: kHbMedi; Current: kHbFina; Next: 6)),
    { alaph at an end }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbMed2; Current: kHbIsol; Next: 1), (Previous: kHbMed2; Current: kHbIsol; Next: 2),
     (Previous: kHbMed2; Current: kHbFin2; Next: 5), (Previous: kHbMed2; Current: kHbIsol; Next: 6)),
    { alaph as fin2 or fin3 }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbIsol; Current: kHbIsol; Next: 1), (Previous: kHbIsol; Current: kHbIsol; Next: 2),
     (Previous: kHbIsol; Current: kHbFin2; Next: 5), (Previous: kHbIsol; Current: kHbIsol; Next: 6)),
    { dalath or rish }
    ((Previous: kHbNoAction; Current: kHbNoAction; Next: 0), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbNoAction; Current: kHbIsol; Next: 1), (Previous: kHbNoAction; Current: kHbIsol; Next: 2),
     (Previous: kHbNoAction; Current: kHbFin3; Next: 5), (Previous: kHbNoAction; Current: kHbIsol; Next: 6)));

function JoiningTypeOf(C: LongWord; Category: TCharCategory): Byte;
var Low_, High_, Middle: LongInt;
begin
  Low_ := 0;
  High_ := High(kJoiningTypes);
  { the last one that isn't after C }
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_ + 1) div 2;
    if kJoiningTypes[Middle] shr 3 <= C then Low_ := Middle else High_ := Middle - 1;
  end;
  { each entry is where a kind begins, with the kind in its lowest three bits }
  if kJoiningTypes[Low_] shr 3 > C then Result := kByCategory else Result := kJoiningTypes[Low_] and 7;
  if Result = kByCategory then
    if Category in kTransparentCategories then Result := kTransparent else Result := 0;
end;

{ THbArabicJoining }

constructor THbArabicJoining.Create(Map: THbMap);
var A: THbArabicAction;
begin
  { 0 if the font doesn't have it }
  for A := kHbIsol to kHbInit do FMasks[A] := Map.OneMaskOf(HbTag(kFeatures[A]));
end;

class function THbArabicJoining.IsFor(Script: THbScript): Boolean;
begin
  case Script of
    { Adlm, Arab, Chrs, Mand, Mani, Mong, Nkoo }
    $41646C6D, $41726162, $43687273, $4D616E64, $4D616E69, $4D6F6E67, $4E6B6F6F: Result := True;
    { Ougr, Phag, Phlp, Rohg, Sogd, Syrc }
    $4F756772, $50686167, $50686C70, $526F6867, $536F6764, $53797263: Result := True;
  else
    Result := False;
  end;
end;

procedure THbArabicJoining.Join(Buffer: THarfBuzzBuffer);
var I, Previous: LongInt; State, JoiningType: Byte; Edge: TJoin; Info: PHbGlyphInfo;
begin
  Info := Buffer.Info;
  Previous := -1;
  State := 0;
  { what is before the text matters too, but it doesn't change }
  for I := 0 to Buffer.ContextLen[0] - 1 do
  begin
    JoiningType := JoiningTypeOf(Buffer.Context[0, I], u_charType(Buffer.Context[0, I]));
    { a mark on a letter doesn't keep it from joining }
    if JoiningType = kTransparent then Continue;
    State := kStates[State, JoiningType].Next;
    Break;
  end;
  for I := 0 to Buffer.Len - 1 do
  begin
    JoiningType := JoiningTypeOf(Info[I].Codepoint, TCharCategory(Info[I].Category));
    { a mark on a letter doesn't keep it from joining }
    if JoiningType = kTransparent then
    begin
      Info[I].ShaperAuxiliary := Ord(kHbNoAction);
      Continue;
    end;
    Edge := kStates[State, JoiningType];
    { the first letter, so only what is before it could change }
    if Previous < 0 then
    begin
      if JoiningType >= kJoinsRight then Buffer.UnsafeToConcatFromOutBuffer(0, I + 1);
    end
    { now it is known that the letter before is joined to this one }
    else if Edge.Previous <> kHbNoAction then
    begin
      Info[Previous].ShaperAuxiliary := Ord(Edge.Previous);
      Buffer.SafeToInsertTatweel(Previous, I + 1);
    end
    { they don't join here, but with other text they might }
    else if (JoiningType >= kJoinsRight) or (State in [2..5]) then Buffer.UnsafeToConcat(Previous, I + 1);
    Info[I].ShaperAuxiliary := Ord(Edge.Current);
    Previous := I;
    State := Edge.Next;
  end;
  { what is after the text tells the shape of the last letter }
  for I := 0 to Buffer.ContextLen[1] - 1 do
  begin
    { how the first letter behind the text joins }
    JoiningType := JoiningTypeOf(Buffer.Context[1, I], u_charType(Buffer.Context[1, I]));
    { marks don't matter }
    if JoiningType = kTransparent then Continue;
    Edge := kStates[State, JoiningType];
    if Previous >= 0 then
      if Edge.Previous <> kHbNoAction then
      begin
        { the last letter gets another form }
        Info[Previous].ShaperAuxiliary := Ord(Edge.Previous);
        Buffer.SafeToInsertTatweel(Previous, Buffer.Len);
      end
      else if State in [2..5] then Buffer.UnsafeToConcat(Previous, Buffer.Len);
    { only one letter counts }
    Break;
  end;
end;

{ each letter gets the mask of its form }
procedure THbArabicJoining.SetupMasks(Buffer: THarfBuzzBuffer; Script: THbScript);
var I: LongInt; Info: PHbGlyphInfo;
begin
  { finds the forms }
  Join(Buffer);
  Info := Buffer.Info;
  if Script = kMongolian then
    { a variation selector goes with its letter }
    for I := 1 to Buffer.Len - 1 do
      case Info[I].Codepoint of
        { the same shape as the letter before it }
        $180B..$180D, $180F: Info[I].ShaperAuxiliary := Info[I - 1].ShaperAuxiliary;
      end;
  for I := 0 to Buffer.Len - 1 do
    Info[I].Mask := Info[I].Mask or FMasks[THbArabicAction(Info[I].ShaperAuxiliary)];
end;

{ THbArabicShaper }

destructor THbArabicShaper.Destroy;
var I: LongInt;
begin
  for I := 0 to High(FFallback) do FFallback[I].Lookup.Free;
  FJoining.Free;
  inherited;
end;

{ Each shape in a stage of its own, as Uniscribe does it, and then the ligatures }
procedure THbArabicShaper.CollectFeatures(Builder: THbMapBuilder);
var A: THbArabicAction; IsArabic: Boolean; Flags: THbFeatureFlags;
begin
  { only Arabic has forms for old fonts }
  IsArabic := Plan.Properties.Script = kArabic;
  { stretched signs come first }
  Builder.EnableFeature(HbTag('stch'));
  Builder.AddGsubPause(RecordStretching);
  { before the forms: letters and marks that belong together }
  Builder.EnableFeature(HbTag('ccmp'), [kHbManualZwj]);
  Builder.EnableFeature(HbTag('locl'), [kHbManualZwj]);
  Builder.AddGsubPause;
  { one feature for each form: alone, at the end, in the middle, at the start }
  for A := kHbIsol to kHbInit do
  begin
    Flags := [kHbManualZwj];
    { only for these there are characters with the shapes }
    if IsArabic and not (A in kSyriacFeatures) then Include(Flags, kHbHasFallback);
    Builder.AddFeature(HbTag(kFeatures[A]), Flags);
    Builder.AddGsubPause;
  end;
  Builder.EnableFeature(HbTag('rlig'), [kHbManualZwj, kHbHasFallback]);
  if IsArabic then Builder.AddGsubPause(FallbackShape);
  Builder.EnableFeature(HbTag('calt'), [kHbManualZwj]);
  { a font with rclt expects it together with calt }
  if not Builder.HasFeature(HbTag('rclt')) then Builder.AddGsubPause;
  Builder.EnableFeature(HbTag('liga'), [kHbManualZwj]);
  Builder.EnableFeature(HbTag('clig'), [kHbManualZwj]);
  Builder.EnableFeature(HbTag('mset'), [kHbManualZwj]);
end;

procedure THbArabicShaper.Prepare;
var A: THbArabicAction;
begin
  FJoining := THbArabicJoining.Create(Plan.Map);
  FHasStretching := Plan.Map.OneMaskOf(HbTag('stch')) <> 0;
  FNeedsFallback := Plan.Properties.Script = kArabic;
  { only if the font has none of the shapes }
  for A := kHbIsol to kHbInit do
    if not (A in kSyriacFeatures) and not Plan.Map.NeedsFallback(HbTag(kFeatures[A])) then FNeedsFallback := False;
end;

procedure THbArabicShaper.SetupMasks(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
  FJoining.SetupMasks(Buffer, Plan.Properties.Script);
end;

{ A sign that covers a word, such as the Syriac abbreviation mark, is made of tiles, and every second one is repeated }
function THbArabicShaper.RecordStretching(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var I: LongInt;
begin
  Result := False;
  if not FHasStretching then Exit;
  for I := 0 to Buffer.Len - 1 do
    { the font has taken the sign apart into its tiles }
    if Buffer.Info[I].Multiplied then
    begin
      { every second one can be repeated }
      if Odd(Buffer.Info[I].LigComponent) then Buffer.Info[I].ShaperAuxiliary := Ord(kHbRepeatedTile)
      else Buffer.Info[I].ShaperAuxiliary := Ord(kHbFixedTile);
      Include(Buffer.Scratch, kHbShaper0);
    end;
end;

function IsTile(const Info: THbGlyphInfo): Boolean; inline;
begin
  Result := THbArabicAction(Info.ShaperAuxiliary) in [kHbFixedTile, kHbRepeatedTile];
end;

{ whether it goes on with a word }
function IsWord(const Info: THbGlyphInfo): Boolean;
begin
  Result := Info.IsDefaultIgnorable or (TCharCategory(Info.Category) in kWordCategories);
end;

{ for the sign over a year, or the one for a name in Syriac }
procedure THbArabicShaper.Stretch(Buffer: THarfBuzzBuffer; Font: THbFont);
const
  kMaxGlyphs = 256;
var
  Cutting, IsRtl: Boolean; ExtraGlyphs, NewLen, I, J, K, N, Start, End_, First, FixedCount, RepeatedCount: LongInt;
  Total, FixedWidth, RepeatedWidth, Remaining, Offset, Overlap, Width: LongInt;
  Copies, MaxCopies, WideRemaining, WideRepeated, Excess: Int64; Info: PHbGlyphInfo; Pos: PHbGlyphPosition;
begin
  { there is no such sign }
  if not (kHbShaper0 in Buffer.Scratch) then Exit;
  { it is easier from the end of the word, so everything goes from right to left here }
  IsRtl := Buffer.Direction = kHbRtl;
  if not IsRtl then Buffer.Reverse;
  ExtraGlyphs := 0;
  { first it is measured how many glyphs are needed, then they are made }
  for Cutting := False to True do
  begin
    { nothing is written in the first round }
    Info := Buffer.Info;
    Pos := Buffer.Pos;
    NewLen := Buffer.Len + ExtraGlyphs;
    { from the end to the start, so that nothing is overwritten }
    J := NewLen;
    I := Buffer.Len;
    while I > 0 do
    begin
      if not IsTile(Info[I - 1]) then
      begin
        Dec(I);
        { what is no tile only moves to its new place }
        if Cutting then
        begin
          Dec(J);
          Info[J] := Info[I];
          Pos[J] := Pos[I];
        end;
        Continue;
      end;
      { widths of the parts that are there once, and of those that can be
        repeated }
      Total := 0;
      FixedWidth := 0;
      RepeatedWidth := 0;
      FixedCount := 0;
      RepeatedCount := 0;
      { the tiles of one sign }
      End_ := I;
      while (I > 0) and IsTile(Info[I - 1]) do
      begin
        Dec(I);
        { each has its own width }
        Width := Font.GlyphHAdvance(Info[I].Codepoint);
        if Info[I].ShaperAuxiliary = Ord(kHbFixedTile) then
        begin
          Inc(FixedWidth, Width);
          Inc(FixedCount);
        end
        { it can be repeated }
        else begin
          Inc(RepeatedWidth, Width);
          Inc(RepeatedCount);
        end;
      end;
      { the word that it covers }
      Start := I;
      First := I;
      while (First > 0) and not IsTile(Info[First - 1]) and IsWord(Info[First - 1]) do
      begin
        Dec(First);
        Inc(Total, Pos[First].XAdvance);
      end;

      { how often the repeated ones fit into what the others leave }
      Copies := 0;
      Remaining := Total - FixedWidth;
      WideRemaining := Int64(Total) - FixedWidth;
      WideRepeated := RepeatedWidth;
      if Font.XScale < 0 then
      begin
        WideRemaining := -WideRemaining;
        WideRepeated := -WideRepeated;
      end;
      { they are there once already }
      if (WideRemaining > WideRepeated) and (WideRepeated > 0) then Copies := WideRemaining div WideRepeated - 1;
      { if it isn't quite long enough one more is added, and they overlap }
      Overlap := 0;
      if (WideRemaining > WideRepeated * (Copies + 1)) and (RepeatedCount > 0) then
      begin
        Inc(Copies);
        Excess := (Copies + 1) * WideRepeated - WideRemaining;
        if Excess > 0 then
        begin
          { the part that they lie over each other is shared out }
          Overlap := Excess div (Copies * RepeatedCount);
          Remaining := 0;
        end;
      end;
      { no more than would fit into a very long word }
      MaxCopies := 0;
      if (RepeatedCount > 0) and (FixedCount + RepeatedCount < kMaxGlyphs) then
        MaxCopies := (kMaxGlyphs - FixedCount - RepeatedCount) div RepeatedCount;
      if Copies > MaxCopies then Copies := MaxCopies;

      if not Cutting then
      begin
        Inc(ExtraGlyphs, Copies * RepeatedCount);
        Continue;
      end;
      Buffer.UnsafeToBreak(First, End_);
      { what is left over goes to both sides }
      Offset := Remaining div 2;
      for K := End_ - 1 downto Start do
      begin
        Width := Font.GlyphHAdvance(Info[K].Codepoint);
        { the tiles lie over the word, so they take no place }
        Pos[K].XAdvance := 0;
        N := 0;
        { each repeated one as often as it was counted }
        while (N = 0) or ((N <= Copies) and (Info[K].ShaperAuxiliary = Ord(kHbRepeatedTile))) do
        begin
          { the pen goes to the left here }
          if IsRtl then
          begin
            Dec(Offset, Width);
            if N > 0 then Inc(Offset, Overlap);
          end;
          { the copies overlap a little, so that no gap is seen }
          Pos[K].XOffset := Offset;
          Dec(J);
          Info[J] := Info[K];
          Pos[J] := Pos[K];
          if not IsRtl then
          begin
            Inc(Offset, Width);
            if N > 0 then Dec(Offset, Overlap);
          end;
          Inc(N);
        end;
      end;
    end;
    { now it is as long as that }
    if Cutting then Buffer.Len := NewLen
    { room for the new ones, before they are made }
    else if not Buffer.Ensure(Buffer.Len + ExtraGlyphs) then Break;
  end;
  if not IsRtl then Buffer.Reverse;
end;

procedure THbArabicShaper.PostprocessGlyphs(Buffer: THarfBuzzBuffer; Font: THbFont);
begin
  Stretch(Buffer, Font);
end;

{ hamza and the like, which go closer to the letter than the other marks, see Unicode's report 53 }
function IsModifierMark(C: LongWord): Boolean;
begin
  case C of
    $0654, $0655, $0658, $06DC, $06E3, $06E7, $06E8, $08CA, $08CB, $08CD..$08CF, $08D3, $08F3: Result := True;
  else
    Result := False;
  end;
end;

{ hamza goes in front of the other marks }
procedure THbArabicShaper.ReorderMarks(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var
  I, J, K, NewStart: LongInt; Below: Boolean; Wanted, NewClass: Byte; Info: PHbGlyphInfo;
  Marks: array[0..kHbMaxCombiningMarks - 1] of THbGlyphInfo;
begin
  { first the marks below, then those above }
  Info := Buffer.Info;
  I := Start;
  for Below := True downto False do
  begin
    { first those below the letter, then those above }
    if Below then Wanted := 220 else Wanted := 230;
    while (I < End_) and (Info[I].CombiningClass < Wanted) do Inc(I);
    if I = End_ then Break;
    { there are none of this class }
    if Info[I].CombiningClass > Wanted then Continue;
    J := I;
    { only those at the start of their class are moved }
    while (J < End_) and (Info[J].CombiningClass = Wanted) and IsModifierMark(Info[J].Codepoint) do Inc(J);
    if I = J then Continue;
    Buffer.MergeClusters(Start, J);
    { out, the others make room, and in again at the start }
    Move(Info[I], Marks, (J - I) * SizeOf(THbGlyphInfo));
    Move(Info[Start], Info[Start + J - I], (I - Start) * SizeOf(THbGlyphInfo));
    Move(Marks, Info[Start], (J - I) * SizeOf(THbGlyphInfo));
    { a class that keeps them in order, so that they can still be put together with their letter }
    NewStart := Start + J - I;
    if Below then NewClass := 25 else NewClass := 26;
    for K := Start to NewStart - 1 do Info[K].SetCombiningClass(NewClass);
    Start := NewStart;
    I := J;
  end;
end;

{ For fonts without rules but with glyphs for the characters that Unicode has for shapes and ligatures, the rules are
  made here }
type
  TRule = record
    { the glyph that it begins with, and what there is afterwards }
    First, Result: Word;
    Rest: array of Word;
  end;
  TRules = array of TRule;

{ the rules in a font are sorted }
procedure AddRule(var Rules: TRules; const Rule: TRule);
var I: LongInt;
begin
  { by their first glyph }
  I := Length(Rules);
  SetLength(Rules, I + 1);
  while (I > 0) and (Rules[I - 1].First > Rule.First) do
  begin
    Rules[I] := Rules[I - 1];
    Dec(I);
  end;
  Rules[I] := Rule;
end;

{ a table of a font is made here, as bytes }
procedure AddWord(var Bytes: TArray<Byte>; Value: Word);
begin
  SetLength(Bytes, Length(Bytes) + 2);
  Bytes[High(Bytes) - 1] := Value shr 8;
  Bytes[High(Bytes)] := Value and $FF;
end;

{ a place that was left open }
procedure SetWord(var Bytes: TArray<Byte>; Offset: LongInt; Value: Word);
begin
  Bytes[Offset] := Value shr 8;
  Bytes[Offset + 1] := Value and $FF;
end;

{ the whole lookup: header, coverage, and rules }
function LookupBytes(const Rules: TRules; IsLigature: Boolean; Flags: Word): TArray<Byte>;
const kSubtable = 8;
var I, J, K, SetIndex, SetCount, SetStart, RuleCount: LongInt; Bytes: TArray<Byte>;

  { a number of two bytes }
  procedure Add(Value: Word);
  begin
    AddWord(Bytes, Value);
  end;

begin
  Bytes := nil;
  { as in a font: the kind, its flags, one subtable and where that is }
  if IsLigature then Add(4) else Add(1);
  Add(Flags);
  Add(1);
  Add(kSubtable);
  { the subtable: its format, where the list of first glyphs is, and a number }
  if IsLigature then Add(1) else Add(2);
  Add(0);
  SetCount := 0;
  for I := 0 to High(Rules) do
    if not IsLigature or (I = 0) or (Rules[I].First <> Rules[I - 1].First) then Inc(SetCount);
  Add(SetCount);
  { what each glyph becomes, in the order of the first glyphs }
  if not IsLigature then
    for I := 0 to High(Rules) do Add(Rules[I].Result)
  else begin
    { room for where each set is, which is only known later }
    for I := 1 to SetCount do Add(0);
    I := 0;
    for SetIndex := 0 to SetCount - 1 do
    begin
      SetStart := Length(Bytes);
      SetWord(Bytes, kSubtable + 6 + SetIndex * 2, SetStart - kSubtable);
      J := I;
      { all rules that begin with the same glyph }
      while (J < Length(Rules)) and (Rules[J].First = Rules[I].First) do Inc(J);
      RuleCount := J - I;
      Add(RuleCount);
      for K := 1 to RuleCount do Add(0);
      for K := I to J - 1 do
      begin
        SetWord(Bytes, SetStart + 2 + (K - I) * 2, Length(Bytes) - SetStart);
        Add(Rules[K].Result);
        { how many glyphs there are, with the first one }
        Add(Length(Rules[K].Rest) + 1);
        for RuleCount := 0 to High(Rules[K].Rest) do Add(Rules[K].Rest[RuleCount]);
      end;
      I := J;
    end;
  end;
  { the list of the first glyphs comes at the end }
  SetWord(Bytes, kSubtable + 2, Length(Bytes) - kSubtable);
  Add(1);
  Add(SetCount);
  for I := 0 to High(Rules) do
    if not IsLigature or (I = 0) or (Rules[I].First <> Rules[I - 1].First) then Add(Rules[I].First);
  Result := Bytes;
end;

procedure THbArabicShaper.CreateFallback(Font: THbFont);

  { False: the font doesn't have it, or its number is too large for a rule }
  function GlyphOf(C: LongWord; out Glyph: Word): Boolean;
  var G: LongWord;
  begin
    Result := (C <> 0) and Font.NominalGlyph(C, G) and (G <= $FFFF);
    if Result then Glyph := G;
  end;

  procedure AddLookup(const Tag: AnsiString; const Rules: TRules; IsLigature: Boolean; Flags: Word);
  var Mask: LongWord;
  begin
    Mask := Plan.Map.OneMaskOf(HbTag(Tag));
    { nobody asks for it, or the font has none of the characters }
    if (Mask = 0) or (Rules = nil) then Exit;
    SetLength(FFallback, Length(FFallback) + 1);
    with FFallback[High(FFallback)] do
    begin
      Bytes := LookupBytes(Rules, IsLigature, Flags);
      Lookup := THbLookup.Create(TFontData.Create(@Bytes[0], Length(Bytes)), kHbGsub);
    end;
    FFallback[High(FFallback)].Mask := Mask;
  end;

  { rows of the characters and the ligature }
  function Ligatures(Table: PWord; Rows, Components: LongInt): TRules;
  var I, J: LongInt; Rule: TRule; Found: Boolean;
  begin
    Result := nil;
    for I := 0 to Rows - 1 do
    begin
      Rule.Rest := nil;
      SetLength(Rule.Rest, Components - 1);
      { only if the font has all of them }
      Found := GlyphOf(Table[0], Rule.First) and GlyphOf(Table[Components], Rule.Result);
      for J := 1 to Components - 1 do Found := Found and GlyphOf(Table[J], Rule.Rest[J - 1]);
      if Found then AddRule(Result, Rule);
      Inc(Table, Components + 1);
    end;
  end;

const kShapeFeatures: array[0..3] of string[4] = ('init', 'medi', 'fina', 'isol');
var Shape: LongInt; C: LongWord; Rules: TRules; Rule: TRule;
begin
  { one lookup for each of the four forms }
  for Shape := 0 to 3 do
  begin
    Rules := nil;
    Rule.Rest := nil;
    { all letters that have such forms in Unicode }
    for C := kFirstShaped to kLastShaped do
      { the shapes that are glyphs of their own }
      if GlyphOf(C, Rule.First) and GlyphOf(kShapes[C, Shape], Rule.Result) and (Rule.First <> Rule.Result) then
        AddRule(Rules, Rule);
    AddLookup(kShapeFeatures[Shape], Rules, False, kHbIgnoreMarks);
  end;
  { long ones first, as they contain the shorter ones }
  AddLookup('rlig', Ligatures(@kLigaturesOf3, Length(kLigaturesOf3), 3), True, kHbIgnoreMarks);
  AddLookup('rlig', Ligatures(@kLigaturesOf2, Length(kLigaturesOf2), 2), True, kHbIgnoreMarks);
  AddLookup('rlig', Ligatures(@kLigaturesOfMarks, Length(kLigaturesOfMarks), 2), True, 0);
end;

function THbArabicShaper.FallbackShape(Font: THbFont; Buffer: THarfBuzzBuffer): Boolean;
var Context: THbApplyContext; I: LongInt;
begin
  Result := FNeedsFallback;
  if not Result then Exit;
  { made for the first text that needs it }
  if not FHasFallback then CreateFallback(Font);
  FHasFallback := True;
  Context := THbApplyContext.Create(kHbGsub, Font, Buffer);
  try
    { one lookup after the other, as if they were in the font }
    for I := 0 to High(FFallback) do
    begin
      Context.LookupMask := FFallback[I].Mask;
      Context.ApplyWhole(FFallback[I].Lookup);
    end;
  finally
    Context.Free;
  end;
end;

end.
