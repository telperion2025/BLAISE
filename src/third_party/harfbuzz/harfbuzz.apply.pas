{ harfbuzz.apply - puts other glyphs in the place of those of a text and moves
  them, as the tables GSUB and GPOS of its font say. After HarfBuzz
  d639197ed529's src/hb-ot-layout-gsubgpos.hh, hb-ot-layout.cc, OT/Layout/GSUB
  and OT/Layout/GPOS, which Chromium 150 has. Copyright 2007-2015 Red Hat, Inc.,
  Google, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. MIT
  licence, see licences/harfbuzz.txt.

  What is different here:
  - The positions that a rule has matched belong to the rule, not to the
    context.
  - HarfBuzz looks at the next two glyphs first if a set has many rules, and
    leaves out those that can't match. That gives the same result; here only
    the first of them is looked at.
  - Corrections for a size in whole pixels are left out, as Blink never gives
    one, and those of variable fonts until there are any. }
unit harfbuzz.apply;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skrifa.font_data, harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout;

const
  kHbMaxContextLength = 64;

type
  THbMatchKind = (kMatchAny, kMatchAlways, kMatchGlyph, kMatchClass, kMatchCoverage);
  { MatchPositions[0] is the glyph that the rule began at }
  THbMatchPositions = array[0..kHbMaxContextLength] of LongInt;

  THbApplyContext = class;

  { goes from glyph to glyph, past those that the lookup doesn't look at }
  THbSkippingIterator = record
  private type
    TOutcome = (kFound, kNotFound, kSkipped);
    TMaySkip = (kDontSkip, kDoSkip, kMaybeSkip);
  private
    C: THbApplyContext;
    LookupProps, Mask: LongWord;
    IgnoreZwnj, IgnoreZwj, IgnoreHidden, PerSyllable: Boolean;
    Syllable: Byte;
    Kind: THbMatchKind;
    MatchData: TFontData;
    { the numbers to match, big-endian; nil: none }
    Values: PByte;
    End_: LongInt;
    procedure Init(Context: THbApplyContext; ContextMatch: Boolean);
    function MaySkip(const Info: THbGlyphInfo): TMaySkip;
    function Match(const Info: THbGlyphInfo): TOutcome;
  public
    Idx: LongInt;
    procedure Reset(Start: LongInt);
    procedure ResetBack(Start: LongInt);
    procedure SetMatch(AKind: THbMatchKind; const AMatchData: TFontData; AValues: PByte);
    { False: there is none that matches. Then Limit is up to where it was looked }
    function Next(out Limit: LongInt): Boolean;
    function Previous(out Limit: LongInt): Boolean;
  end;

  THbApplyContext = class
  private
    { one iterator for the glyphs of the rule itself, one for what is around
      them }
    FInput, FContext: THbSkippingIterator;
    FTableIndex: THbTableIndex;
    FTable: THbLayoutTable;
    FGdef: THbGdef;
    FHasGlyphClasses: Boolean;
    FLookupProps: LongWord;
    { lookups may call lookups, but not without end }
    FNestingLeft: LongInt;
    { the letter that was found for the last mark, and how far the search came }
    FLastBase, FLastBaseUntil: LongInt;
    procedure InitIterators;
    procedure SetLookupProps(Props: LongWord);
    { whether the lookup looks at this glyph at all }
    function CheckGlyphProperty(const Info: THbGlyphInfo; Props: LongWord): Boolean;
    procedure SetGlyphClass(Glyph: LongWord; ClassGuess: Word; Ligature, Component: Boolean);
    procedure ReplaceGlyph(Glyph: LongWord);
    function Recurse(LookupIndex: LongInt): Boolean;
    function ApplyLookup(Lookup: THbLookup): Boolean;
    function ApplySubtable(const S: THbSubtable): Boolean;
    function ApplyForward(Lookup: THbLookup): Boolean;
    function ApplyBackward(Lookup: THbLookup): Boolean;

    { these three look for the glyphs of a rule: at the place itself, before it,
      and after it }
    function MatchInput(Count: LongInt; Values: PByte; Kind: THbMatchKind; const MatchData: TFontData;
      out MatchEnd: LongInt; out Positions: THbMatchPositions; out Components: LongInt): Boolean;
    function MatchBacktrack(Count: LongInt; Values: PByte; Kind: THbMatchKind; const MatchData: TFontData;
      out Start: LongInt): Boolean;
    function MatchLookahead(Count: LongInt; Values: PByte; Kind: THbMatchKind; const MatchData: TFontData;
      StartIndex: LongInt; out EndIndex: LongInt): Boolean;
    procedure Ligate(Count: LongInt; const Positions: THbMatchPositions; MatchEnd: LongInt; Glyph: LongWord;
      Components: LongInt);
    procedure ApplyRecords(Count: LongInt; var Positions: THbMatchPositions; RecordCount: LongInt;
      const Records: TFontData; MatchEnd: LongInt);

    { contexts: rules that only call other lookups. The number is the format of
      the table }
    function ApplyContextRule(InputCount: LongInt; Input: PByte; RecordCount: LongInt; const Records: TFontData;
      Kind: THbMatchKind; const MatchData: TFontData): Boolean;
    function ApplyContextSet(const Rules: TFontData; Kind: THbMatchKind; const MatchData: TFontData): Boolean;
    function ApplyContext3(const S: THbSubtable): Boolean;
    function ApplyChainRule(BacktrackCount: LongInt; Backtrack: PByte; InputCount: LongInt; Input: PByte;
      LookaheadCount: LongInt; Lookahead: PByte; RecordCount: LongInt; const Records: TFontData; Kind: THbMatchKind;
      const BacktrackData, InputData, LookaheadData: TFontData): Boolean;
    function ApplyChainSet(const Rules: TFontData; Kind: THbMatchKind;
      const BacktrackData, InputData, LookaheadData: TFontData): Boolean;
    function ApplyChainContext3(const S: THbSubtable): Boolean;

    { substitutions }
    function ApplyMultiple(const Sequence: TFontData): Boolean;
    function ApplyAlternate(const Alternates: TFontData): Boolean;
    function ApplyLigatures(const Ligatures: TFontData): Boolean;
    function ApplyReverseChain(const S: THbSubtable; Index: LongInt): Boolean;

    { positions }
    function ApplyValue(Format: Word; const Base: TFontData; Offset: LongInt; var P: THbGlyphPosition): Boolean;
    function ApplyPair(const S: THbSubtable; Index: LongInt): Boolean;
    function ApplyPairClasses(const S: THbSubtable): Boolean;
    function ApplyCursive(const S: THbSubtable; Index: LongInt): Boolean;
    function FindBase(const S: THbSubtable; BasesOnly: Boolean; const Coverage: THbCoverage): Boolean;
    function ApplyMark(const S: THbSubtable; MarkIndex, GlyphIndex: LongInt; const Anchors: TFontData;
      GlyphPos: LongInt): Boolean;
    function ApplyMarkBase(const S: THbSubtable; MarkIndex: LongInt): Boolean;
    function ApplyMarkLigature(const S: THbSubtable; MarkIndex: LongInt): Boolean;
    function ApplyMarkMark(const S: THbSubtable; MarkIndex: LongInt): Boolean;
  public
    Font: THbFont;
    Buffer: THarfBuzzBuffer;
    Direction: THbDirection;
    { which glyphs have the feature }
    LookupMask: LongWord;
    { joiners are passed over }
    AutoZwnj, AutoZwj: Boolean;
    { nothing goes beyond a syllable }
    PerSyllable: Boolean;
    Random: Boolean;
    constructor Create(Table: THbTableIndex; Font: THbFont; Buffer: THarfBuzzBuffer);
    { one lookup, over the whole text }
    function Apply(LookupIndex: LongInt): Boolean;
    { one that the font doesn't have }
    function ApplyWhole(Lookup: THbLookup): Boolean;
    { the next glyph after From that is no mark, if it has the feature }
    function NextBase(From: LongInt; out Next: LongInt): Boolean;
  end;

{ whether the lookup of GSUB would change these glyphs. ZeroContext: only if it
  needs nothing before and after them }
function HbWouldSubstitute(Face: THbFace; LookupIndex: LongInt; const Glyphs: array of LongWord;
  ZeroContext: Boolean): Boolean;

{ before GSUB: what GDEF says of each glyph }
procedure HbSubstituteStart(Font: THbFont; Buffer: THarfBuzzBuffer);
{ before and after GPOS }
procedure HbPositionStart(Buffer: THarfBuzzBuffer);
procedure HbPositionFinishOffsets(Buffer: THarfBuzzBuffer);

implementation

const
  kMaxNestingLevel = 64;
  kMaxFeatureValue = 255;

  { of THbGlyphPosition.AttachType }
  kAttachMark = 1;
  kAttachCursive = 2;

{ numbers in fonts have their high byte first }
function ReadWord(P: PByte): Word; inline;
begin
  Result := P[0] shl 8 or P[1];
end;

{ what a rule says about a glyph can be its number, its class, or a list that it
  is in }
function MatchValue(const Info: THbGlyphInfo; Value: Word; Kind: THbMatchKind; const Data: TFontData): Boolean;
var Classes: THbClassDefinition; Coverage: THbCoverage;
begin
  case Kind of
    kMatchGlyph: Result := Info.Codepoint = Value;
    kMatchClass:
    begin
      Classes.Data := Data;
      Result := Classes.ClassOf(Info.Codepoint) = Value;
    end;
    kMatchCoverage:
    begin
      { no coverage at all }
      if Value = 0 then Exit(False);
      Coverage.Data := Data.From(Value);
      Result := Coverage.IndexOf(Info.Codepoint) <> kHbNotCovered;
    end;
  else
    Result := True;
  end;
end;

{ THbSkippingIterator }

procedure THbSkippingIterator.Init(Context: THbApplyContext; ContextMatch: Boolean);
begin
  C := Context;
  End_ := C.Buffer.Len;
  Kind := kMatchAny;
  Values := nil;
  LookupProps := C.FLookupProps;
  { joiners are only looked at where a rule asks for them }
  IgnoreZwnj := (C.FTableIndex = kHbGpos) or (ContextMatch and C.AutoZwnj);
  IgnoreZwj := ContextMatch or C.AutoZwj;
  IgnoreHidden := C.FTableIndex = kHbGpos;
  { what is only around the glyphs needn't have the feature itself }
  if ContextMatch then Mask := $FFFFFFFF else Mask := C.LookupMask;
  { only substitutions stop at the end of a syllable }
  PerSyllable := (C.FTableIndex = kHbGsub) and C.PerSyllable;
  Syllable := 0;
end;

{ what the next glyphs have to be }
procedure THbSkippingIterator.SetMatch(AKind: THbMatchKind; const AMatchData: TFontData; AValues: PByte);
begin
  Kind := AKind;
  MatchData := AMatchData;
  Values := AValues;
end;

{ for going forwards from Start. The syllable is the one of the current glyph }
procedure THbSkippingIterator.Reset(Start: LongInt);
begin
  Idx := Start;
  End_ := C.Buffer.Len;
  Syllable := C.Buffer.Cur[0].Syllable;
end;

{ for going backwards }
procedure THbSkippingIterator.ResetBack(Start: LongInt);
begin
  Idx := Start;
  Syllable := C.Buffer.Cur[0].Syllable;
end;

function THbSkippingIterator.MaySkip(const Info: THbGlyphInfo): TMaySkip;
begin
  { the lookup's flags say that it passes over glyphs of this kind }
  if not C.CheckGlyphProperty(Info, LookupProps) then Exit(kDoSkip);
  { invisible ones are passed over, unless the rule names them }
  if Info.IsDefaultIgnorable and (IgnoreZwnj or not Info.IsZwnj) and (IgnoreZwj or not Info.IsZwj) and
    (IgnoreHidden or not Info.IsHidden) then Exit(kMaybeSkip);
  Result := kDontSkip;
end;

function THbSkippingIterator.Match(const Info: THbGlyphInfo): TOutcome;
var Skip: TMaySkip; Value: Word; Yes, Maybe: Boolean;
begin
  Skip := MaySkip(Info);
  if Skip = kDoSkip then Exit(kSkipped);
  Yes := False;
  Maybe := False;
  { the feature is off for this glyph, or it belongs to another syllable }
  if (Info.Mask and Mask <> 0) and not (PerSyllable and (Syllable <> 0) and (Syllable <> Info.Syllable)) then
  begin
    { the rule doesn't name any glyph, so what can't be seen doesn't count }
    if Kind = kMatchAny then Maybe := True
    else begin
      { without values each glyph will do }
      if Values <> nil then Value := ReadWord(Values) else Value := 0;
      Yes := MatchValue(Info, Value, Kind, MatchData);
    end;
  end;
  { a glyph that may be skipped is still taken if the rule names it }
  if Yes or (Maybe and (Skip = kDontSkip)) then Result := kFound
  else if Skip = kDontSkip then Result := kNotFound
  else Result := kSkipped;
end;

{ the next glyph that counts, if it is the right one }
function THbSkippingIterator.Next(out Limit: LongInt): Boolean;
begin
  while Idx < End_ - 1 do
  begin
    Inc(Idx);
    case Match(C.Buffer.Info[Idx]) of
      kFound:
      begin
        { on to the next number of the rule }
        if Values <> nil then Inc(Values, 2);
        Limit := Idx + 1;
        Exit(True);
      end;
      kNotFound:
      begin
        Limit := Idx + 1;
        Exit(False);
      end;
    end;
  end;
  { the text ends before anything was found }
  Limit := End_;
  Result := False;
end;

function THbSkippingIterator.Previous(out Limit: LongInt): Boolean;
begin
  while Idx > 0 do
  begin
    Dec(Idx);
    { what is before has been written already }
    case Match(C.Buffer.OutInfo[Idx]) of
      kFound:
      begin
        { the next glyph has the next value }
        if Values <> nil then Inc(Values, 2);
        Limit := Idx;
        Exit(True);
      end;
      kNotFound:
      begin
        { nothing before this place can change the answer }
        if Idx > 1 then Limit := Idx - 1 else Limit := 0;
        Exit(False);
      end;
    end;
  end;
  Limit := 0;
  Result := False;
end;

{ THbApplyContext }

constructor THbApplyContext.Create(Table: THbTableIndex; Font: THbFont; Buffer: THarfBuzzBuffer);
begin
  FTableIndex := Table;
  FTable := Font.Face.Table[Table];
  FGdef := Font.Face.Gdef;
  { fonts that don't say what is a mark get a guess instead }
  FHasGlyphClasses := FGdef.HasGlyphClasses;
  FNestingLeft := kMaxNestingLevel;
  Self.Font := Font;
  Self.Buffer := Buffer;
  Direction := Buffer.Direction;
  { the lowest bit is for all text }
  LookupMask := 1;
  AutoZwnj := True;
  AutoZwj := True;
end;

{ again after each change of the flags }
procedure THbApplyContext.InitIterators;
begin
  FInput.Init(Self, False);
  FContext.Init(Self, True);
end;

procedure THbApplyContext.SetLookupProps(Props: LongWord);
begin
  FLookupProps := FGdef.CheckLookupProps(Props);
  InitIterators;
end;

{ flags of a lookup say what it passes over: letters, ligatures, or marks of
  some classes }
function THbApplyContext.CheckGlyphProperty(const Info: THbGlyphInfo; Props: LongWord): Boolean;
var GlyphProps: Word;
begin
  GlyphProps := Info.GlyphProps;
  { bases, ligatures or marks are left out as a whole }
  if GlyphProps and Props and kHbIgnoreFlags <> 0 then Exit(False);
  if GlyphProps and kHbMark <> 0 then
  begin
    { only the marks of one set }
    if Props and kHbUseMarkFilteringSet <> 0 then Exit(FGdef.MarkSetCovers(Props shr 16, Info.Codepoint));
    { only the marks of one class }
    if Props and kHbMarkAttachmentType <> 0 then
      Exit(Props and kHbMarkAttachmentType = GlyphProps and kHbMarkAttachmentType);
  end;
  Result := True;
end;

{ of the glyph that takes the place of the current one }
procedure THbApplyContext.SetGlyphClass(Glyph: LongWord; ClassGuess: Word; Ligature, Component: Boolean);
var Props: Word;
begin
  { so that later lookups know that it may be there now }
  Buffer.Digest.Add(Glyph);
  Props := Buffer.Cur[0].GlyphProps or kHbSubstituted;
  { as a ligature it is one again }
  if Ligature then Props := (Props or kHbLigated) and not kHbMultiplied;
  if Component then Props := Props or kHbMultiplied;
  { the font's own classes go before what can be guessed }
  if FHasGlyphClasses then Props := Props and kHbPreserve or FGdef.GlyphProps(Glyph)
  else if ClassGuess <> 0 then Props := Props and kHbPreserve or ClassGuess;
  Buffer.Cur[0].GlyphProps := Props;
end;

{ one glyph for another }
procedure THbApplyContext.ReplaceGlyph(Glyph: LongWord);
begin
  SetGlyphClass(Glyph, 0, False, False);
  Buffer.ReplaceGlyph(Glyph);
end;

{ calls another lookup from within a rule }
function THbApplyContext.Recurse(LookupIndex: LongInt): Boolean;
var SavedProps: LongWord; Lookup: THbLookup;
begin
  { a font may have rules that call each other without end }
  Dec(Buffer.MaxOps);
  if (FNestingLeft = 0) or (Buffer.MaxOps < 0) then
  begin
    Buffer.Successful := False;
    Exit(False);
  end;
  Lookup := FTable.Lookup(LookupIndex);
  if Lookup = nil then Exit(False);
  Dec(FNestingLeft);
  { the rules that it calls have flags of their own }
  SavedProps := FLookupProps;
  SetLookupProps(Lookup.Props);
  Result := ApplyLookup(Lookup);
  SetLookupProps(SavedProps);
  Inc(FNestingLeft);
end;

function THbApplyContext.ApplyLookup(Lookup: THbLookup): Boolean;
var I: LongInt;
begin
  for I := 0 to High(Lookup.Subtables) do
    { the digest says quickly that a glyph can't be there }
    if Lookup.Subtables[I].Digest.MayHave(Buffer.Cur[0].Codepoint) and ApplySubtable(Lookup.Subtables[I]) then
      Exit(True);
  Result := False;
end;

{ does the first glyph have to be there, and what then }
function THbApplyContext.ApplySubtable(const S: THbSubtable): Boolean;
var Index: LongInt; Glyph: LongWord; Classes, Classes1, Classes2: THbClassDefinition; None: TFontData;
begin
  { each kind has a list of the glyphs that it can begin with }
  Glyph := Buffer.Cur[0].Codepoint;
  Index := S.Coverage.IndexOf(Glyph);
  if Index = kHbNotCovered then Exit(False);
  Result := False;
  case S.Kind of
    kSingleSubst1:
    begin
      { the same distance for all of them }
      ReplaceGlyph((Glyph + S.Data.U16(4)) and $FFFF);
      Result := True;
    end;
    { each has a glyph of its own }
    kSingleSubst2:
      if Index < S.Data.U16(4) then
      begin
        ReplaceGlyph(S.Data.U16(6 + Index * 2));
        Result := True;
      end;
    kMultipleSubst: Result := ApplyMultiple(HbOffsetInList(S.Data, 4, Index));
    kAlternateSubst: Result := ApplyAlternate(HbOffsetInList(S.Data, 4, Index));
    kLigatureSubst: Result := ApplyLigatures(HbOffsetInList(S.Data, 4, Index));
    kReverseChainSubst: Result := ApplyReverseChain(S, Index);
    { here a rule is a list of glyphs }
    kContext1:
    begin
      None := TFontData.Create(nil, 0);
      { the rules are chosen by the first glyph }
      Result := ApplyContextSet(HbOffsetInList(S.Data, 4, Index), kMatchGlyph, None);
    end;
    kContext2:
    begin
      Classes.Data := S.Data.At16(4);
      { the rules are chosen by the class of the first glyph }
      Result := ApplyContextSet(HbOffsetInList(S.Data, 6, Classes.ClassOf(Glyph)), kMatchClass, Classes.Data);
    end;
    kContext3: Result := ApplyContext3(S);
    kChainContext1:
    begin
      None := TFontData.Create(nil, 0);
      Result := ApplyChainSet(HbOffsetInList(S.Data, 4, Index), kMatchGlyph, None, None, None);
    end;
    { the same with text around it }
    kChainContext2:
    begin
      { three lists of classes: before, at the place, and after }
      Classes1.Data := S.Data.At16(4);
      Classes.Data := S.Data.At16(6);
      Classes2.Data := S.Data.At16(8);
      Result := ApplyChainSet(HbOffsetInList(S.Data, 10, Classes.ClassOf(Glyph)), kMatchClass, Classes1.Data,
        Classes.Data, Classes2.Data);
    end;
    kChainContext3: Result := ApplyChainContext3(S);
    { the same value for all of them }
    kSinglePos1:
    begin
      { one value for all of them }
      ApplyValue(S.Data.U16(4), S.Data, 6, Buffer.Pos[Buffer.Idx]);
      Inc(Buffer.Idx);
      Result := True;
    end;
    kSinglePos2:
      if Index < S.Data.U16(6) then
      begin
        { a value for each; how long one is says the number of its bits }
        ApplyValue(S.Data.U16(4), S.Data, 8 + Index * 2 * PopCnt(Byte(S.Data.U16(4))), Buffer.Pos[Buffer.Idx]);
        Inc(Buffer.Idx);
        Result := True;
      end;
    { the rest is only for GPOS }
    kPairPos1: Result := ApplyPair(S, Index);
    kPairPos2: Result := ApplyPairClasses(S);
    kCursivePos: Result := ApplyCursive(S, Index);
    kMarkBasePos: Result := ApplyMarkBase(S, Index);
    kMarkLigPos: Result := ApplyMarkLigature(S, Index);
    kMarkMarkPos: Result := ApplyMarkMark(S, Index);
  end;
end;

{ ------------------------------------------------------------ matching --- }

{ Marks that belong to a component of a ligature only go together with others of the same one }
function THbApplyContext.MatchInput(Count: LongInt; Values: PByte; Kind: THbMatchKind; const MatchData: TFontData;
  out MatchEnd: LongInt; out Positions: THbMatchPositions; out Components: LongInt): Boolean;
type
  TLigBase = (kNotChecked, kMayNotSkip, kMaySkip);
var
  I, J: LongInt; FirstId, FirstComponent, ThisId, ThisComponent: LongWord; LigBase: TLigBase; Found: Boolean;
  Info: PHbGlyphInfo;
begin
  MatchEnd := 0;
  Components := Buffer.Cur[0].LigComponentCount;
  Positions[0] := Buffer.Idx;
  { a rule for one glyph alone matches already }
  if Count = 1 then
  begin
    MatchEnd := Buffer.Idx + 1;
    Exit(True);
  end;
  { longer rules are errors in the font }
  if Count > kHbMaxContextLength then Exit(False);
  FInput.Reset(Buffer.Idx);
  FInput.SetMatch(Kind, MatchData, Values);
  { marks on a ligature must stay with it }
  FirstId := Buffer.Cur[0].LigId;
  FirstComponent := Buffer.Cur[0].LigComponent;
  LigBase := kNotChecked;
  { the first one is there already, so it begins with the second }
  for I := 1 to Count - 1 do
  begin
    { the first one that doesn't match ends it }
    if not FInput.Next(MatchEnd) then Exit(False);
    Positions[I] := FInput.Idx;
    Info := @Buffer.Info[FInput.Idx];
    ThisId := Info.LigId;
    ThisComponent := Info.LigComponent;
    { the first one hangs on a part of a ligature }
    if (FirstId <> 0) and (FirstComponent <> 0) then
    begin
      if (FirstId <> ThisId) or (FirstComponent <> ThisComponent) then
      begin
        { but if the ligature itself is passed over, they may go together }
        if LigBase = kNotChecked then
        begin
          Found := False;
          { back to the ligature that they hang on }
          J := Buffer.OutLen;
          while (J > 0) and (Buffer.OutInfo[J - 1].LigId = FirstId) do
          begin
            Dec(J);
            if Buffer.OutInfo[J].LigComponent = 0 then
            begin
              Found := True;
              Break;
            end;
          end;
          if Found and (FInput.MaySkip(Buffer.OutInfo[J]) = kDoSkip) then LigBase := kMaySkip
          else LigBase := kMayNotSkip;
        end;
        { once known, it is the same for all marks after it }
        if LigBase = kMayNotSkip then
        begin
          MatchEnd := 0;
          Exit(False);
        end;
      end;
    end
    { it hangs on a ligature that the first one doesn't belong to }
    else if (ThisId <> 0) and (ThisComponent <> 0) and (ThisId <> FirstId) then
    begin
      MatchEnd := 0;
      Exit(False);
    end;
    { a ligature counts as many as it is made of }
    Inc(Components, Info.LigComponentCount);
  end;
  MatchEnd := FInput.Idx + 1;
  Result := True;
end;

{ what must be before }
function THbApplyContext.MatchBacktrack(Count: LongInt; Values: PByte; Kind: THbMatchKind; const MatchData: TFontData;
  out Start: LongInt): Boolean;
var I: LongInt;
begin
  Start := Buffer.BacktrackLen;
  if Count = 0 then Exit(True);
  { backwards from the glyph }
  FContext.ResetBack(Start);
  FContext.SetMatch(Kind, MatchData, Values);
  for I := 1 to Count do
    if not FContext.Previous(Start) then Exit(False);
  { where the match began }
  Start := FContext.Idx;
  Result := True;
end;

{ what must be behind }
function THbApplyContext.MatchLookahead(Count: LongInt; Values: PByte; Kind: THbMatchKind; const MatchData: TFontData;
  StartIndex: LongInt; out EndIndex: LongInt): Boolean;
var I: LongInt;
begin
  EndIndex := StartIndex;
  if Count = 0 then Exit(True);
  { one before, as it always goes on first }
  FContext.Reset(StartIndex - 1);
  FContext.SetMatch(Kind, MatchData, Values);
  for I := 1 to Count do
    if not FContext.Next(EndIndex) then Exit(False);
  EndIndex := FContext.Idx + 1;
  Result := True;
end;

{ Makes one glyph of those at Positions. The marks between them stay, and are told which component they belong to, for
  GPOS. If all are marks, or a base and marks, it is no real ligature }
procedure THbApplyContext.Ligate(Count: LongInt; const Positions: THbMatchPositions; MatchEnd: LongInt;
  Glyph: LongWord; Components: LongInt);
var
  IsBaseLigature, IsMarkLigature, IsLigature: Boolean; I, SoFar, Last, This: LongInt; LigId, LastLigId: LongWord;
  ClassGuess: Word;

  function NewComponent: LongInt;
  begin
    { the parts are counted through all the glyphs that come together }
    if This < Last then Result := SoFar - Last + This else Result := SoFar;
  end;

begin
  Buffer.MergeClusters(Buffer.Idx, MatchEnd);
  { a base with marks stays a base, and marks stay a mark }
  IsBaseLigature := Buffer.Info[Positions[0]].IsBaseGlyph;
  IsMarkLigature := Buffer.Info[Positions[0]].IsMark;
  for I := 1 to Count - 1 do
    if not Buffer.Info[Positions[I]].IsMark then
    begin
      IsBaseLigature := False;
      IsMarkLigature := False;
      Break;
    end;
  { with one letter it is a letter with marks and not a ligature }
  IsLigature := not IsBaseLigature and not IsMarkLigature;
  if IsLigature then
  begin
    { a real ligature gets a number, so that its marks can be found }
    ClassGuess := kHbLigature;
    LigId := Buffer.AllocateLigId;
  end
  else begin
    ClassGuess := 0;
    LigId := 0;
  end;
  { marks that follow must know which part they hung on before }
  LastLigId := Buffer.Cur[0].LigId;
  Last := Buffer.Cur[0].LigComponentCount;
  SoFar := Last;
  if IsLigature then
  begin
    Buffer.Cur[0].SetLigPropsForLigature(LigId, Components);
    { a mark that begins a ligature is no longer one }
    if Buffer.Cur[0].Category = 6 { NonSpacingMark } then Buffer.Cur[0].SetCategory(5 { OtherLetter });
  end;
  SetGlyphClass(Glyph, ClassGuess, True, False);
  Buffer.ReplaceGlyph(Glyph);
  for I := 1 to Count - 1 do
  begin
    { what is between stays, and hangs on a part of the new glyph }
    while (Buffer.Idx < Positions[I]) and Buffer.Successful do
    begin
      if IsLigature then
      begin
        { the part that it had in the old ligature is counted from the new one }
        This := Buffer.Cur[0].LigComponent;
        if This = 0 then This := Last;
        Buffer.Cur[0].SetLigPropsForMark(LigId, NewComponent);
      end;
      Buffer.NextGlyph;
    end;
    { the glyph that goes away may have been a ligature too }
    LastLigId := Buffer.Cur[0].LigId;
    Last := Buffer.Cur[0].LigComponentCount;
    Inc(SoFar, Last);
    { the glyph itself is in the ligature now, so it is left out }
    Inc(Buffer.Idx);
  end;
  { the marks after it that belonged to its last part }
  if not IsMarkLigature and (LastLigId <> 0) then
    for I := Buffer.Idx to Buffer.Len - 1 do
    begin
      if Buffer.Info[I].LigId <> LastLigId then Break;
      This := Buffer.Info[I].LigComponent;
      if This = 0 then Break;
      Buffer.Info[I].SetLigPropsForMark(LigId, NewComponent);
    end;
end;

{ The lookups of a rule that has matched, each at one of its glyphs. When one of them changes how many glyphs there
  are, the positions of the others move }
procedure THbApplyContext.ApplyRecords(Count: LongInt; var Positions: THbMatchPositions; RecordCount: LongInt;
  const Records: TFontData; MatchEnd: LongInt);
var I, J, End_, Delta, At_, Next, OldLen: LongInt;
begin
  { from here on they are distances from the start of what was written }
  Delta := Buffer.BacktrackLen - Buffer.Idx;
  End_ := MatchEnd + Delta;
  for J := 0 to Count - 1 do Inc(Positions[J], Delta);
  for I := 0 to RecordCount - 1 do
  begin
    { no memory, or too much work }
    if not Buffer.Successful then Break;
    At_ := Records.U16(I * 4);
    { the font names a glyph that the rule doesn't have }
    if At_ >= Count then Continue;
    OldLen := Buffer.BacktrackLen + Buffer.LookaheadLen;
    { an earlier lookup may have made the text shorter }
    if Positions[At_] >= OldLen then Continue;
    if not Buffer.MoveTo(Positions[At_]) then Break;
    if Buffer.MaxOps <= 0 then Break;
    { the lookup did nothing here }
    if not Recurse(Records.U16(I * 4 + 2)) then Continue;
    Delta := Buffer.BacktrackLen + Buffer.LookaheadLen - OldLen;
    { there are as many as before }
    if Delta = 0 then Continue;
    Inc(End_, Delta);
    { more was taken away than there was after this glyph }
    if End_ < Positions[At_] then
    begin
      Inc(Delta, Positions[At_] - End_);
      End_ := Positions[At_];
    end;
    Next := At_ + 1;
    { there are more now, so there must be room for their positions }
    if Delta > 0 then
    begin
      if Delta + Count > kHbMaxContextLength then Break;
    end
    { there are fewer now, so some positions are gone }
    else begin
      if Delta < Next - Count then Delta := Next - Count;
      Dec(Next, Delta);
    end;
    { those after it move }
    Move(Positions[Next], Positions[Next + Delta], (Count - Next) * SizeOf(Positions[0]));
    Inc(Next, Delta);
    Inc(Count, Delta);
    { the new ones follow each other }
    for J := At_ + 1 to Next - 1 do Positions[J] := Positions[J - 1] + 1;
    { and the rest is as much further on as there are more }
    for J := Next to Count - 1 do Inc(Positions[J], Delta);
  end;
  { the lookup goes on after all that has matched }
  Buffer.MoveTo(End_);
end;

{ ---------------------------------------------------------- in context --- }

{ Input is what comes after the first glyph }
function THbApplyContext.ApplyContextRule(InputCount: LongInt; Input: PByte; RecordCount: LongInt;
  const Records: TFontData; Kind: THbMatchKind; const MatchData: TFontData): Boolean;
var MatchEnd, Components: LongInt; Positions: THbMatchPositions;
begin
  if (InputCount = 0) or (InputCount > kHbMaxContextLength) then Exit(False);
  Result := MatchInput(InputCount, Input, Kind, MatchData, MatchEnd, Positions, Components);
  if Result then
  begin
    { the glyphs may not be the same if a line is broken here }
    Buffer.UnsafeToBreak(Buffer.Idx, MatchEnd);
    ApplyRecords(InputCount, Positions, RecordCount, Records, MatchEnd);
  end
  else
    { with other text beside it the rule might match }
    Buffer.UnsafeToConcat(Buffer.Idx, MatchEnd);
end;

function THbApplyContext.ApplyContextSet(const Rules: TFontData; Kind: THbMatchKind;
  const MatchData: TFontData): Boolean;
var I, InputCount, RecordCount: LongInt; Rule: TFontData;
begin
  for I := 0 to LongInt(Rules.U16(0)) - 1 do
  begin
    Rule := Rules.At16(2 + I * 2);
    InputCount := Rule.U16(0);
    RecordCount := Rule.U16(2);
    { the file ends before the rule does }
    if (InputCount = 0) or not Rule.Has(0, 4 + (InputCount - 1) * 2 + RecordCount * 4) then Continue;
    { the first glyph is known already, so the list begins with the second }
    if ApplyContextRule(InputCount, Rule.Data + 4, RecordCount, Rule.From(4 + (InputCount - 1) * 2), Kind,
      MatchData) then Exit(True);
  end;
  Result := False;
end;

function THbApplyContext.ApplyContext3(const S: THbSubtable): Boolean;
var GlyphCount, RecordCount: LongInt;
begin
  GlyphCount := S.Data.U16(2);
  RecordCount := S.Data.U16(4);
  if (GlyphCount = 0) or not S.Data.Has(0, 6 + GlyphCount * 2 + RecordCount * 4) then Exit(False);
  { from the second one on, as the first was found by its coverage }
  Result := ApplyContextRule(GlyphCount, S.Data.Data + 8, RecordCount, S.Data.From(6 + GlyphCount * 2), kMatchCoverage,
    S.Data);
end;

function THbApplyContext.ApplyChainRule(BacktrackCount: LongInt; Backtrack: PByte; InputCount: LongInt; Input: PByte;
  LookaheadCount: LongInt; Lookahead: PByte; RecordCount: LongInt; const Records: TFontData; Kind: THbMatchKind;
  const BacktrackData, InputData, LookaheadData: TFontData): Boolean;
var Start, End_, MatchEnd, Components: LongInt; Positions: THbMatchPositions;
begin
  if (InputCount = 0) or (InputCount > kHbMaxContextLength) then Exit(False);
  End_ := Buffer.Idx;
  Result := MatchInput(InputCount, Input, Kind, InputData, MatchEnd, Positions, Components);
  { first what is after, as that is quicker to look at }
  if Result then Result := MatchLookahead(LookaheadCount, Lookahead, Kind, LookaheadData, MatchEnd, End_);
  if not Result then
  begin
    Buffer.UnsafeToConcat(Buffer.Idx, End_);
    Exit;
  end;
  { all is there, but not the text before it }
  if not MatchBacktrack(BacktrackCount, Backtrack, Kind, BacktrackData, Start) then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(Start, End_);
    Exit(False);
  end;
  { the rule matches, so a line can't be broken in here }
  Buffer.UnsafeToBreakFromOutBuffer(Start, End_);
  ApplyRecords(InputCount, Positions, RecordCount, Records, MatchEnd);
end;

type
  { a rule: what is before, the glyphs themselves and what is after, each with
    its count before it }
  TChainRule = record
    BacktrackCount, InputCount, LookaheadCount, RecordCount: LongInt;
    { the first of Input is left out if it is not in the rule }
    BacktrackAt, InputAt, LookaheadAt, RecordsAt: LongInt;
  end;

{ FirstIsThere: the list of the glyphs themselves has the first one as well }
function ReadChainRule(const Data: TFontData; Offset: LongInt; FirstIsThere: Boolean; out R: TChainRule): Boolean;
var Input: LongInt;
begin
  R.BacktrackCount := Data.U16(Offset);
  R.BacktrackAt := Offset + 2;
  Input := R.BacktrackAt + R.BacktrackCount * 2;
  { then the glyphs of the rule itself }
  R.InputCount := Data.U16(Input);
  R.InputAt := Input + 2 + Ord(FirstIsThere) * 2;
  R.LookaheadAt := Input + 2 + (R.InputCount - 1) * 2 + Ord(FirstIsThere) * 2;
  { those after it }
  R.LookaheadCount := Data.U16(R.LookaheadAt);
  Inc(R.LookaheadAt, 2);
  R.RecordsAt := R.LookaheadAt + R.LookaheadCount * 2;
  { and what to do }
  R.RecordCount := Data.U16(R.RecordsAt);
  Inc(R.RecordsAt, 2);
  { the file may end before the rule does }
  Result := (R.InputCount > 0) and Data.Has(0, R.RecordsAt + R.RecordCount * 4);
end;

function THbApplyContext.ApplyChainSet(const Rules: TFontData; Kind: THbMatchKind;
  const BacktrackData, InputData, LookaheadData: TFontData): Boolean;
var
  I, Count, Limit, UnsafeTo: LongInt; Rule: TFontData; R: TChainRule; First: PHbGlyphInfo; Matches: Boolean;
begin
  Count := Rules.U16(0);
  { Many fonts have hundreds of rules in a set, of which nearly all fail at the next glyph }
  First := nil;
  if Count > 4 then
  begin
    FContext.Reset(Buffer.Idx);
    FContext.SetMatch(kMatchAlways, InputData, nil);
    { only a glyph that no rule can pass over may be used for this }
    if FContext.Next(Limit) and (FContext.MaySkip(Buffer.Info[FContext.Idx]) = kDontSkip) then
      First := @Buffer.Info[FContext.Idx];
  end;
  UnsafeTo := -1;
  for I := 0 to Count - 1 do
  begin
    Rule := Rules.At16(2 + I * 2);
    if not ReadChainRule(Rule, 0, False, R) then Continue;
    if First <> nil then
    begin
      Matches := True;
      { the next glyph is in the rule itself, or in what comes after }
      if R.InputCount > 1 then Matches := MatchValue(First^, Rule.U16(R.InputAt), Kind, InputData)
      else if R.LookaheadCount > 0 then Matches := MatchValue(First^, Rule.U16(R.LookaheadAt), Kind, LookaheadData);
      { no need to look any further }
      if not Matches then
      begin
        UnsafeTo := Limit;
        Continue;
      end;
    end;
    if ApplyChainRule(R.BacktrackCount, Rule.Data + R.BacktrackAt, R.InputCount, Rule.Data + R.InputAt,
      R.LookaheadCount, Rule.Data + R.LookaheadAt, R.RecordCount, Rule.From(R.RecordsAt), Kind, BacktrackData,
      InputData, LookaheadData) then
    begin
      { the rules that were left out might match with other text }
      if UnsafeTo >= 0 then Buffer.UnsafeToConcat(Buffer.Idx, UnsafeTo);
      Exit(True);
    end;
  end;
  { the same if none matched }
  if UnsafeTo >= 0 then Buffer.UnsafeToConcat(Buffer.Idx, UnsafeTo);
  Result := False;
end;

{ the format in which each place has a list of glyphs of its own }
function THbApplyContext.ApplyChainContext3(const S: THbSubtable): Boolean;
var R: TChainRule;
begin
  if not ReadChainRule(S.Data, 2, True, R) then Exit(False);
  Result := ApplyChainRule(R.BacktrackCount, S.Data.Data + R.BacktrackAt, R.InputCount, S.Data.Data + R.InputAt,
    R.LookaheadCount, S.Data.Data + R.LookaheadAt, R.RecordCount, S.Data.From(R.RecordsAt), kMatchCoverage, S.Data,
    S.Data, S.Data);
end;

{ ---------------------------------------------------------------- GSUB --- }

{ one glyph becomes several, or none }
function THbApplyContext.ApplyMultiple(const Sequence: TFontData): Boolean;
var I, Count: LongInt; ClassGuess: Word; LigId: LongWord;
begin
  Count := Sequence.U16(0);
  { one for one is like any other replacement }
  if Count = 1 then
  begin
    ReplaceGlyph(Sequence.U16(2));
    Exit(True);
  end;
  if Count = 0 then
  begin
    Buffer.DeleteGlyph;
    Exit(True);
  end;
  { the parts of a ligature are bases again }
  if Buffer.Cur[0].IsLigature then ClassGuess := kHbBaseGlyph else ClassGuess := 0;
  LigId := Buffer.Cur[0].LigId;
  for I := 0 to Count - 1 do
  begin
    { if it is attached to a ligature, it stays so }
    if LigId = 0 then Buffer.Cur[0].SetLigPropsForComponent(I);
    SetGlyphClass(Sequence.U16(2 + I * 2), ClassGuess, False, True);
    Buffer.OutputGlyph(Sequence.U16(2 + I * 2));
  end;
  { the old one has been replaced by all of these }
  Buffer.SkipGlyph;
  Result := True;
end;

function THbApplyContext.ApplyAlternate(const Alternates: TFontData): Boolean;
var Count, Index: LongInt;
begin
  Count := Alternates.U16(0);
  if Count = 0 then Exit(False);
  { the value of the feature is in the mask, at the place of the lookup's }
  Index := (LookupMask and Buffer.Cur[0].Mask) shr BsfDWord(LookupMask);
  if (Index = kMaxFeatureValue) and Random then
  begin
    { what comes out depends on the whole text }
    Buffer.UnsafeToBreak(0, Buffer.Len);
    { HarfBuzz multiplies in 32 bits, too }
    Buffer.RandomState := LongWord(QWord(Buffer.RandomState) * 48271) mod 2147483647;
    Index := LongInt(Buffer.RandomState mod LongWord(Count)) + 1;
  end;
  { 0 means that the feature is off }
  if (Index > Count) or (Index = 0) then Exit(False);
  ReplaceGlyph(Alternates.U16(Index * 2));
  Result := True;
end;

function THbApplyContext.ApplyLigatures(const Ligatures: TFontData): Boolean;
var
  I, Count, SetCount, Limit, MatchEnd, Components: LongInt; Ligature, None: TFontData; First: PHbGlyphInfo;
  Positions: THbMatchPositions; ToConcat: Boolean;
begin
  SetCount := Ligatures.U16(0);
  None := TFontData.Create(nil, 0);
  { the second glyph, to leave out quickly what doesn't begin so }
  First := nil;
  if SetCount > 1 then
  begin
    FContext.Reset(Buffer.Idx);
    FContext.SetMatch(kMatchAlways, None, nil);
    { only a glyph that no rule can pass over may be used for this }
    if FContext.Next(Limit) and (FContext.MaySkip(Buffer.Info[FContext.Idx]) = kDontSkip) then
      First := @Buffer.Info[FContext.Idx];
  end;
  ToConcat := False;
  Result := False;
  for I := 0 to SetCount - 1 do
  begin
    Ligature := Ligatures.At16(2 + I * 2);
    Count := Ligature.U16(2);
    if (Count = 0) or not Ligature.Has(0, 4 + (Count - 1) * 2) then Continue;
    { a ligature of one glyph is just another glyph }
    if Count = 1 then
    begin
      ReplaceGlyph(Ligature.U16(0));
      Result := True;
      Break;
    end;
    { it can't be this one, but with other text it might }
    if (First <> nil) and (First.Codepoint <> Ligature.U16(4)) then
    begin
      ToConcat := True;
      Continue;
    end;
    if Count > kHbMaxContextLength then Continue;
    if not MatchInput(Count, Ligature.Data + 4, kMatchGlyph, None, MatchEnd, Positions, Components) then
    begin
      Buffer.UnsafeToConcat(Buffer.Idx, MatchEnd);
      Continue;
    end;
    { the first one that matches is taken, so fonts have the long ones first }
    Ligate(Count, Positions, MatchEnd, Ligature.U16(0), Components);
    Result := True;
    Break;
  end;
  if ToConcat then Buffer.UnsafeToConcat(Buffer.Idx, Limit);
end;

{ The glyph after this one has been replaced already, but the one before it not }
function THbApplyContext.ApplyReverseChain(const S: THbSubtable; Index: LongInt): Boolean;
var BacktrackCount, LookaheadCount, LookaheadAt, SubstituteAt, Start, End_: LongInt; Glyph: LongWord;
begin
  { it can't be called by another rule }
  if FNestingLeft <> kMaxNestingLevel then Exit(False);
  BacktrackCount := S.Data.U16(4);
  LookaheadAt := 6 + BacktrackCount * 2;
  LookaheadCount := S.Data.U16(LookaheadAt);
  SubstituteAt := LookaheadAt + 2 + LookaheadCount * 2;
  if (Index >= S.Data.U16(SubstituteAt)) or not S.Data.Has(0, SubstituteAt + 4 + Index * 2) then Exit(False);
  End_ := 0;
  { the glyph itself is found by the coverage, so only those around it are
    left }
  Result := MatchBacktrack(BacktrackCount, S.Data.Data + 6, kMatchCoverage, S.Data, Start) and
    MatchLookahead(LookaheadCount, S.Data.Data + LookaheadAt + 2, kMatchCoverage, S.Data, Buffer.Idx + 1, End_);
  if not Result then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(Start, End_);
    Exit;
  end;
  Buffer.UnsafeToBreakFromOutBuffer(Start, End_);
  Glyph := S.Data.U16(SubstituteAt + 2 + Index * 2);
  SetGlyphClass(Glyph, 0, False, False);
  Buffer.Cur[0].Codepoint := Glyph;
  { the caller goes on to the one before }
end;

{ ---------------------------------------------------------------- GPOS --- }

{ Format says which numbers there are; they are at Offset in Base. Result: whether one of them is not 0 }
function THbApplyContext.ApplyValue(Format: Word; const Base: TFontData; Offset: LongInt;
  var P: THbGlyphPosition): Boolean;
var IsHorizontal: Boolean;

  function Take: LongInt;
  begin
    Result := Base.I16(Offset);
    Inc(Offset, 2);
  end;

  { what the font says about its settings }
  function TakeDevice: TFontData;
  begin
    Result := Base.At16(Offset);
    Inc(Offset, 2);
  end;

var V: LongInt; Device: TFontData;
begin
  Result := False;
  IsHorizontal := HbIsHorizontal(Direction);
  { to the side }
  if Format and 1 <> 0 then
  begin
    V := Take;
    Result := Result or (V <> 0);
    Inc(P.XOffset, Font.EmScaleX(V));
  end;
  { up and down }
  if Format and 2 <> 0 then
  begin
    V := Take;
    Result := Result or (V <> 0);
    Inc(P.YOffset, Font.EmScaleY(V));
  end;
  { how far to go on in a line }
  if Format and 4 <> 0 then
  begin
    V := Take;
    if IsHorizontal then
    begin
      Result := Result or (V <> 0);
      Inc(P.XAdvance, Font.EmScaleX(V));
    end;
  end;
  { how far to go on in a column }
  if Format and 8 <> 0 then
  begin
    V := Take;
    if not IsHorizontal then
    begin
      Result := Result or (V <> 0);
      { up is positive in the font, but text goes down }
      Dec(P.YAdvance, Font.EmScaleY(V));
    end;
  end;
  { what follows only changes with the settings of the font }
  if not Font.IsVaried then Exit;
  { bits 16 to 128: small changes to each of the four values }
  if Format and 16 <> 0 then
  begin
    Device := TakeDevice;
    Result := Result or not Device.IsEmpty;
    Inc(P.XOffset, Font.DeviceDeltaX(Device));
  end;
  if Format and 32 <> 0 then
  begin
    Device := TakeDevice;
    Result := Result or not Device.IsEmpty;
    Inc(P.YOffset, Font.DeviceDeltaY(Device));
  end;
  if Format and 64 <> 0 then
  begin
    Device := TakeDevice;
    if IsHorizontal then
    begin
      Result := Result or not Device.IsEmpty;
      Inc(P.XAdvance, Font.DeviceDeltaX(Device));
    end;
  end;
  { up is less than 0 in vertical text }
  if Format and 128 <> 0 then
  begin
    Device := TakeDevice;
    if not IsHorizontal then
    begin
      Result := Result or not Device.IsEmpty;
      Dec(P.YAdvance, Font.DeviceDeltaY(Device));
    end;
  end;
end;

{ two glyphs next to each other, by their numbers }
function THbApplyContext.ApplyPair(const S: THbSubtable; Index: LongInt): Boolean;
var
  Other, Limit, Lo, Hi, M, RecordSize, At_: LongInt; Format1, Format2, Len1, Len2: Word; Pairs: TFontData;
  Glyph, G: LongWord; Applied: Boolean;
begin
  { with the next glyph that is not passed over }
  FInput.Idx := Buffer.Idx;
  if not FInput.Next(Limit) then
  begin
    Buffer.UnsafeToConcat(Buffer.Idx, Limit);
    Exit(False);
  end;
  Other := FInput.Idx;
  Format1 := S.Data.U16(4);
  Format2 := S.Data.U16(6);
  Len1 := PopCnt(Byte(Format1));
  Len2 := PopCnt(Byte(Format2));
  { the second glyph, and then the values of both }
  RecordSize := (1 + Len1 + Len2) * 2;
  Pairs := HbOffsetInList(S.Data, 8, Index);
  Glyph := Buffer.Info[Other].Codepoint;
  { they are in order, so it is halved again and again }
  Lo := 0;
  Hi := LongInt(Pairs.U16(0)) - 1;
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    At_ := 2 + M * RecordSize;
    G := Pairs.U16(At_);
    if Glyph < G then Hi := M - 1
    else if Glyph > G then Lo := M + 1
    else begin
      Applied := (Len1 > 0) and ApplyValue(Format1, Pairs, At_ + 2, Buffer.Pos[Buffer.Idx]);
      if (Len2 > 0) and ApplyValue(Format2, Pairs, At_ + 2 + Len1 * 2, Buffer.Pos[Other]) then Applied := True;
      { a line that ended here would change their places }
      if Applied then Buffer.UnsafeToBreak(Buffer.Idx, Other + 1);
      if Len2 > 0 then
      begin
        { the second glyph is not to be the first one of another pair }
        Inc(Other);
        Buffer.UnsafeToBreak(Buffer.Idx, Other + 1);
      end;
      Buffer.Idx := Other;
      Exit(True);
    end;
  end;
  { nothing found }
  Buffer.UnsafeToConcat(Buffer.Idx, Other + 1);
  Result := False;
end;

{ the same by classes, which makes the table much smaller }
function THbApplyContext.ApplyPairClasses(const S: THbSubtable): Boolean;
var
  Other, Limit, At_: LongInt; Format1, Format2, Len1, Len2: Word; First, Second: THbClassDefinition;
  Class1, Class2: LongInt; Applied: Boolean;
begin
  FInput.Idx := Buffer.Idx;
  if not FInput.Next(Limit) then
  begin
    Buffer.UnsafeToConcat(Buffer.Idx, Limit);
    Exit(False);
  end;
  { the second one of the pair }
  Other := FInput.Idx;
  First.Data := S.Data.At16(8);
  Second.Data := S.Data.At16(10);
  { each pair of classes has a value in the table }
  Class1 := First.ClassOf(Buffer.Cur[0].Codepoint);
  Class2 := Second.ClassOf(Buffer.Info[Other].Codepoint);
  { classes that the table has nothing for }
  if (Class1 >= S.Data.U16(12)) or (Class2 >= S.Data.U16(14)) then
  begin
    Buffer.UnsafeToConcat(Buffer.Idx, Other + 1);
    Exit(False);
  end;
  Format1 := S.Data.U16(4);
  Format2 := S.Data.U16(6);
  Len1 := PopCnt(Byte(Format1));
  Len2 := PopCnt(Byte(Format2));
  { a row for each class of the first glyph, a column for each of the second }
  At_ := 16 + (Len1 + Len2) * 2 * (Class1 * S.Data.U16(14) + Class2);
  Applied := (Len1 > 0) and ApplyValue(Format1, S.Data, At_, Buffer.Pos[Buffer.Idx]);
  if (Len2 > 0) and ApplyValue(Format2, S.Data, At_ + Len1 * 2, Buffer.Pos[Other]) then Applied := True;
  if Applied then Buffer.UnsafeToBreak(Buffer.Idx, Other + 1) else Buffer.UnsafeToConcat(Buffer.Idx, Other + 1);
  if Len2 > 0 then
  begin
    { the second glyph is not to be the first one of another pair }
    Inc(Other);
    Buffer.UnsafeToBreak(Buffer.Idx, Other + 1);
  end;
  Buffer.Idx := Other;
  Result := True;
end;

procedure GetAnchor(Font: THbFont; const Anchor: TFontData; out X, Y: Single);
begin
  X := 0;
  Y := 0;
  { format 2 has a correction for whole pixels }
  if (Anchor.U16(0) < 1) or (Anchor.U16(0) > 3) then Exit;
  X := Font.EmFScaleX(Anchor.I16(2));
  Y := Font.EmFScaleY(Anchor.I16(4));
  if (Anchor.U16(0) <> 3) or not Font.IsVaried then Exit;
  X := X + Font.DeviceDeltaX(Anchor.At16(6));
  Y := Y + Font.DeviceDeltaY(Anchor.At16(8));
end;

{ A chain that leads away from the glyph I is turned round, so that all lead to NewParent }
procedure ReverseCursiveMinorOffset(P: PHbGlyphPosition; Len, I: LongInt; Direction: THbDirection;
  NewParent: LongInt);
var Chain, J: LongInt; AttachType: Byte;
begin
  Chain := P[I].AttachChain;
  AttachType := P[I].AttachType;
  { it hangs on nothing }
  if (Chain = 0) or (AttachType and kAttachCursive = 0) then Exit;
  P[I].AttachChain := 0;
  J := I + Chain;
  { stop at a circle }
  if (J < 0) or (J >= Len) or (J = NewParent) or (Chain = -32768) then Exit;
  { the rest of the chain first }
  ReverseCursiveMinorOffset(P, Len, J, Direction, NewParent);
  if HbIsHorizontal(Direction) then P[J].YOffset := -P[I].YOffset else P[J].XOffset := -P[I].XOffset;
  P[J].AttachChain := -Chain;
  P[J].AttachType := AttachType;
end;

{ where the pen leaves one glyph it has to enter the next }
function THbApplyContext.ApplyCursive(const S: THbSubtable; Index: LongInt): Boolean;
var
  Entry, Exit_: TFontData; I, J, Limit, PreviousIndex, D, Child, Parent, K, XOffset, YOffset: LongInt;
  EntryX, EntryY, ExitX, ExitY: Single; P: PHbGlyphPosition;
begin
  if Index >= S.Data.U16(4) then Exit(False);
  Entry := S.Data.At16(6 + Index * 4);
  { it isn't joined to the one before }
  if Entry.IsEmpty then Exit(False);
  FInput.Idx := Buffer.Idx;
  if not FInput.Previous(Limit) then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(Limit, Buffer.Idx + 1);
    Exit(False);
  end;
  I := FInput.Idx;
  J := Buffer.Idx;
  PreviousIndex := S.Coverage.IndexOf(Buffer.Info[I].Codepoint);
  Exit_ := TFontData.Create(nil, 0);
  { where the glyph before is left }
  if (PreviousIndex <> kHbNotCovered) and (PreviousIndex < S.Data.U16(4)) then
    Exit_ := S.Data.At16(8 + PreviousIndex * 4);
  if Exit_.IsEmpty then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(I, J + 1);
    Exit(False);
  end;
  Buffer.UnsafeToBreak(I, J + 1);
  GetAnchor(Font, Exit_, ExitX, ExitY);
  GetAnchor(Font, Entry, EntryX, EntryY);
  P := Buffer.Pos;
  { along the line }
  case Direction of
    kHbLtr:
    begin
      { the first glyph ends where it is left, and the second begins where it is
        entered }
      P[I].XAdvance := HbRound(ExitX) + P[I].XOffset;
      D := HbRound(EntryX) + P[J].XOffset;
      Dec(P[J].XAdvance, D);
      Dec(P[J].XOffset, D);
    end;
    { the same in the other three directions }
    kHbRtl:
    begin
      D := HbRound(ExitX) + P[I].XOffset;
      Dec(P[I].XAdvance, D);
      Dec(P[I].XOffset, D);
      P[J].XAdvance := HbRound(EntryX) + P[J].XOffset;
    end;
    kHbTtb:
    begin
      P[I].YAdvance := HbRound(ExitY) + P[I].YOffset;
      D := HbRound(EntryY) + P[J].YOffset;
      Dec(P[J].YAdvance, D);
      Dec(P[J].YOffset, D);
    end;
    kHbBtt:
    begin
      D := HbRound(ExitY) + P[I].YOffset;
      Dec(P[I].YAdvance, D);
      Dec(P[I].YOffset, D);
      P[J].YAdvance := HbRound(EntryY);
    end;
  end;
  { Across it: one of them is moved, and with it all that hang on it. Which one the lookup says }
  Child := I;
  Parent := J;
  XOffset := HbRound(EntryX - ExitX);
  YOffset := HbRound(EntryY - ExitY);
  { the lookup says that the first one stays where it is }
  if FLookupProps and kHbRightToLeft = 0 then
  begin
    K := Child;
    Child := Parent;
    Parent := K;
    XOffset := -XOffset;
    YOffset := -YOffset;
  end;
  { if Child was connected to another one before, that one now hangs on it }
  ReverseCursiveMinorOffset(P, Buffer.Len, Child, Direction, Parent);
  Inc(Buffer.Idx);
  Result := True;
  P[Child].AttachChain := Parent - Child;
  { too far away for the number that it is kept in }
  if P[Child].AttachChain <> Parent - Child then
  begin
    P[Child].AttachChain := 0;
    Exit;
  end;
  P[Child].AttachType := kAttachCursive;
  Include(Buffer.Scratch, kHbHasGposAttachment);
  if HbIsHorizontal(Direction) then P[Child].YOffset := YOffset else P[Child].XOffset := XOffset;
  { the two may not hang on each other }
  if P[Parent].AttachChain = -P[Child].AttachChain then
  begin
    P[Parent].AttachChain := 0;
    if HbIsHorizontal(Direction) then P[Parent].YOffset := 0 else P[Parent].XOffset := 0;
  end;
end;

{ Looks for the last glyph before this one that is no mark, for FLastBase. What was found for the mark before it is
  still true }
function THbApplyContext.FindBase(const S: THbSubtable; BasesOnly: Boolean; const Coverage: THbCoverage): Boolean;
var J: LongInt; Outcome: THbSkippingIterator.TOutcome;

  { Of a glyph that became several, marks go to the first; but if there is something between them, that is not so }
  function Accept(I: LongInt): Boolean;
  var A, B: PHbGlyphInfo;
  begin
    A := @Buffer.Info[I];
    { the first part of it, or never one of several }
    if not A.Multiplied or (A.LigComponent = 0) or (I = 0) then Exit(True);
    B := @Buffer.Info[I - 1];
    Result := B.IsMark or not B.Multiplied or (A.LigId <> B.LigId) or (A.LigComponent <> B.LigComponent + 1);
  end;

begin
  FInput.LookupProps := kHbIgnoreMarks;
  { this began again further back, so nothing is known }
  if FLastBaseUntil > Buffer.Idx then
  begin
    FLastBaseUntil := 0;
    FLastBase := -1;
  end;
  J := Buffer.Idx;
  while J > FLastBaseUntil do
  begin
    Outcome := FInput.Match(Buffer.Info[J - 1]);
    { a later part of a glyph that became several is passed over }
    if BasesOnly and (Outcome = kFound) and not Accept(J - 1) and
      (Coverage.IndexOf(Buffer.Info[J - 1].Codepoint) = kHbNotCovered) then Outcome := kSkipped;
    if Outcome = kFound then
    begin
      FLastBase := J - 1;
      Break;
    end;
    Dec(J);
  end;
  { up to here the text needn't be looked at again }
  FLastBaseUntil := Buffer.Idx;
  Result := FLastBase >= 0;
  if not Result then Buffer.UnsafeToConcatFromOutBuffer(0, Buffer.Idx + 1);
end;

{ Puts the mark at Buffer.Idx on the glyph at GlyphPos. Anchors has a row for each glyph and a column for each class of
  marks }
function THbApplyContext.ApplyMark(const S: THbSubtable; MarkIndex, GlyphIndex: LongInt; const Anchors: TFontData;
  GlyphPos: LongInt): Boolean;
var
  Marks, MarkAnchor, Anchor: TFontData; MarkClass, ClassCount: LongInt; MarkX, MarkY, BaseX, BaseY: Single;
  P: PHbGlyphPosition;
begin
  ClassCount := S.Data.U16(6);
  Marks := S.Data.At16(8);
  MarkClass := 0;
  MarkAnchor := TFontData.Create(nil, 0);
  { the class of the mark, and the point in it that is to lie on the base }
  if MarkIndex < Marks.U16(0) then
  begin
    MarkClass := Marks.U16(2 + MarkIndex * 4);
    MarkAnchor := Marks.At16(4 + MarkIndex * 4);
  end;
  if (GlyphIndex >= Anchors.U16(0)) or (MarkClass >= ClassCount) then Exit(False);
  Anchor := Anchors.At16(2 + (GlyphIndex * ClassCount + MarkClass) * 2);
  { if there is none, another subtable may have it }
  if Anchor.IsEmpty then Exit(False);
  Buffer.UnsafeToBreak(GlyphPos, Buffer.Idx + 1);
  GetAnchor(Font, MarkAnchor, MarkX, MarkY);
  GetAnchor(Font, Anchor, BaseX, BaseY);
  P := @Buffer.Pos[Buffer.Idx];
  P.AttachChain := GlyphPos - Buffer.Idx;
  { too far away for the number that it is kept in }
  if P.AttachChain <> GlyphPos - Buffer.Idx then P.AttachChain := 0
  else begin
    { the two points come to lie on each other }
    P.AttachType := kAttachMark;
    P.XOffset := HbRound(BaseX - MarkX);
    P.YOffset := HbRound(BaseY - MarkY);
    { it is worked out at the end, when all advances are known }
    Include(Buffer.Scratch, kHbHasGposAttachment);
  end;
  Inc(Buffer.Idx);
  Result := True;
end;

{ a mark on a letter }
function THbApplyContext.ApplyMarkBase(const S: THbSubtable; MarkIndex: LongInt): Boolean;
var Bases: THbCoverage; BaseIndex: LongInt;
begin
  Bases.Data := S.Data.At16(4);
  if not FindBase(S, True, Bases) then Exit(False);
  { is there a point for a mark on this letter }
  BaseIndex := Bases.IndexOf(Buffer.Info[FLastBase].Codepoint);
  if BaseIndex = kHbNotCovered then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(FLastBase, Buffer.Idx + 1);
    Exit(False);
  end;
  Result := ApplyMark(S, MarkIndex, BaseIndex, S.Data.At16(10), FLastBase);
end;

{ a mark on a ligature, which has points for each part }
function THbApplyContext.ApplyMarkLigature(const S: THbSubtable; MarkIndex: LongInt): Boolean;
var
  Ligatures: THbCoverage; LigIndex, Count, Component: LongInt; Attach: TFontData; LigId, MarkComponent: LongWord;
begin
  Ligatures.Data := S.Data.At16(4);
  if not FindBase(S, False, Ligatures) then Exit(False);
  { which ligature it is }
  LigIndex := Ligatures.IndexOf(Buffer.Info[FLastBase].Codepoint);
  Attach := TFontData.Create(nil, 0);
  { a list of points for each part of the ligature }
  if LigIndex <> kHbNotCovered then Attach := HbOffsetInList(S.Data.At16(10), 0, LigIndex);
  Count := Attach.U16(0);
  if Count = 0 then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(FLastBase, Buffer.Idx + 1);
    Exit(False);
  end;
  { If the mark belongs to a component, to that one; else to the last }
  LigId := Buffer.Info[FLastBase].LigId;
  MarkComponent := Buffer.Cur[0].LigComponent;
  Component := Count - 1;
  if (LigId <> 0) and (LigId = Buffer.Cur[0].LigId) and (MarkComponent > 0) and (LongInt(MarkComponent) < Count) then
    Component := MarkComponent - 1;
  Result := ApplyMark(S, MarkIndex, Component, Attach, FLastBase);
end;

function THbApplyContext.ApplyMarkMark(const S: THbSubtable; MarkIndex: LongInt): Boolean;
var
  J, Limit, Index: LongInt; Id1, Id2, Component1, Component2: LongWord; Good: Boolean; Others: THbCoverage;
begin
  { the glyph right before it, whatever the lookup leaves out }
  FInput.Idx := Buffer.Idx;
  FInput.LookupProps := FLookupProps and not LongWord(kHbIgnoreFlags);
  if not FInput.Previous(Limit) then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(Limit, Buffer.Idx + 1);
    Exit(False);
  end;
  J := FInput.Idx;
  { only a mark that is right there }
  Good := Buffer.Info[J].IsMark;
  if Good then
  begin
    { both must belong to the same part of a ligature, or to none }
    Id1 := Buffer.Cur[0].LigId;
    Id2 := Buffer.Info[J].LigId;
    Component1 := Buffer.Cur[0].LigComponent;
    Component2 := Buffer.Info[J].LigComponent;
    if Id1 = Id2 then
      { on the same base, or on the same component of a ligature }
      Good := (Id1 = 0) or (Component1 = Component2)
    else
      { one of them may itself be a ligature of marks }
      Good := ((Id1 > 0) and (Component1 = 0)) or ((Id2 > 0) and (Component2 = 0));
  end;
  Index := kHbNotCovered;
  if Good then
  begin
    Others.Data := S.Data.At16(4);
    Index := Others.IndexOf(Buffer.Info[J].Codepoint);
  end;
  { nothing that this mark could sit on }
  if Index = kHbNotCovered then
  begin
    Buffer.UnsafeToConcatFromOutBuffer(J, Buffer.Idx + 1);
    Exit(False);
  end;
  Result := ApplyMark(S, MarkIndex, Index, S.Data.At16(10), J);
end;

{ -------------------------------------------------------- the whole text --- }

function THbApplyContext.ApplyForward(Lookup: THbLookup): Boolean;
var J: LongInt; Info: PHbGlyphInfo;
begin
  Result := False;
  while Buffer.Successful do
  begin
    Info := Buffer.Info;
    J := Buffer.Idx;
    { on to the next glyph that the lookup may have something for }
    while (J < Buffer.Len) and not (Lookup.Digest.MayHave(Info[J].Codepoint) and (Info[J].Mask and LookupMask <> 0) and
      CheckGlyphProperty(Info[J], FLookupProps)) do Inc(J);
    if (J > Buffer.Idx) and not Buffer.NextGlyphs(J - Buffer.Idx) then Break;
    if Buffer.Idx >= Buffer.Len then Break;
    { when it has done something, it has gone on by itself }
    if ApplyLookup(Lookup) then Result := True else Buffer.NextGlyph;
  end;
end;

function THbApplyContext.ApplyBackward(Lookup: THbLookup): Boolean;
var Info: PHbGlyphInfo;
begin
  Result := False;
  repeat
    { the glyphs are replaced where they are }
    Info := Buffer.Cur[0];
    { the digest first, as it is quick }
    if Lookup.Digest.MayHave(Info.Codepoint) and (Info.Mask and LookupMask <> 0) and
      CheckGlyphProperty(Info^, FLookupProps) and ApplyLookup(Lookup) then Result := True;
    Dec(Buffer.Idx);
  until Buffer.Idx < 0;
end;

{ one lookup for the whole text }
function THbApplyContext.Apply(LookupIndex: LongInt): Boolean;
var Lookup: THbLookup;
begin
  Lookup := FTable.Lookup(LookupIndex);
  Result := (Lookup <> nil) and ApplyWhole(Lookup);
end;

{ the next glyph that is no mark }
function THbApplyContext.NextBase(From: LongInt; out Next: LongInt): Boolean;
var Limit: LongInt;
begin
  { marks are passed over }
  if FLookupProps <> kHbIgnoreMarks then SetLookupProps(kHbIgnoreMarks);
  FInput.Idx := From;
  Result := FInput.Next(Limit);
  Next := FInput.Idx;
end;

function THbApplyContext.ApplyWhole(Lookup: THbLookup): Boolean;
begin
  { none of its glyphs are in the text }
  if (Buffer.Len = 0) or (LookupMask = 0) or not Lookup.Digest.MayIntersect(Buffer.Digest) then
    Exit(False);
  FLastBase := -1;
  FLastBaseUntil := 0;
  SetLookupProps(Lookup.Props);
  if Lookup.IsReverse then
  begin
    { in place }
    Buffer.Idx := Buffer.Len - 1;
    Exit(ApplyBackward(Lookup));
  end;
  { what is replaced is written beside what is read }
  if FTableIndex = kHbGsub then Buffer.ClearOutput;
  Buffer.Idx := 0;
  Result := ApplyForward(Lookup);
  if FTableIndex = kHbGsub then Buffer.Sync;
end;

{ -------------------------------------------------------- would it apply --- }

function WouldMatch(const Glyphs: array of LongWord; Count: LongInt; Values: PByte; Kind: THbMatchKind;
  const Data: TFontData): Boolean;
var I: LongInt; Info: THbGlyphInfo;
begin
  if Count <> Length(Glyphs) then Exit(False);
  { the first one was found by the coverage }
  for I := 1 to Count - 1 do
  begin
    Info.Codepoint := Glyphs[I];
    if not MatchValue(Info, ReadWord(Values + (I - 1) * 2), Kind, Data) then Exit(False);
  end;
  Result := True;
end;

{ would this lookup change these glyphs? The shapers for India ask that }
function HbWouldSubstitute(Face: THbFace; LookupIndex: LongInt; const Glyphs: array of LongWord;
  ZeroContext: Boolean): Boolean;
var Lookup: THbLookup;

  { one subtable is asked }
  function Would(const S: THbSubtable): Boolean;
  var
    I, J, Index, Count: LongInt; Set_, Rule, MatchData: TFontData; Classes: THbClassDefinition; R: TChainRule;
    Kind: THbMatchKind;
  begin
    Result := False;
    if S.Kind = kNoSubtable then Exit;
    Index := S.Coverage.IndexOf(Glyphs[0]);
    { these change one glyph alone }
    case S.Kind of
      kSingleSubst1, kSingleSubst2, kMultipleSubst, kAlternateSubst, kReverseChainSubst:
        Result := (Length(Glyphs) = 1) and (Index <> kHbNotCovered);
      kLigatureSubst:
      begin
        Set_ := HbOffsetInList(S.Data, 4, Index);
        for I := 0 to LongInt(Set_.U16(0)) - 1 do
        begin
          Rule := Set_.At16(2 + I * 2);
          { the rule for a ligature has the number of its glyphs in it }
          Count := Rule.U16(2);
          { it needs more or fewer }
          if Count <> Length(Glyphs) then Continue;
          Result := True;
          for J := 1 to Count - 1 do Result := Result and (Glyphs[J] = Rule.U16(4 + (J - 1) * 2));
          { one that matches is enough }
          if Result then Exit;
        end;
      end;
      kContext1, kContext2, kChainContext1, kChainContext2:
      begin
        Kind := kMatchGlyph;
        MatchData := TFontData.Create(nil, 0);
        case S.Kind of
          { the rules for this first glyph }
          kContext1, kChainContext1: Set_ := HbOffsetInList(S.Data, 4, Index);
        else
          Kind := kMatchClass;
          { or for its class }
          if S.Kind = kContext2 then MatchData := S.Data.At16(4) else MatchData := S.Data.At16(6);
          Classes.Data := MatchData;
          if S.Kind = kContext2 then J := 6 else J := 10;
          Set_ := HbOffsetInList(S.Data, J, Classes.ClassOf(Glyphs[0]));
        end;
        for I := 0 to LongInt(Set_.U16(0)) - 1 do
        begin
          Rule := Set_.At16(2 + I * 2);
          { rules without text around them }
          if (S.Kind = kContext1) or (S.Kind = kContext2) then
          begin
            Count := Rule.U16(0);
            { the file may end before the rule does }
            if (Count > 0) and Rule.Has(0, 4 + (Count - 1) * 2) and
              WouldMatch(Glyphs, Count, Rule.Data + 4, Kind, MatchData) then Exit(True);
          end
          else if ReadChainRule(Rule, 0, False, R) and
            { without anything around it, or whatever that is }
            (not ZeroContext or ((R.BacktrackCount = 0) and (R.LookaheadCount = 0))) and
            WouldMatch(Glyphs, R.InputCount, Rule.Data + R.InputAt, Kind, MatchData) then Exit(True);
        end;
      end;
      { these don't look at the first one }
      kContext3:
      begin
        { a list for each place }
        Count := S.Data.U16(2);
        Result := S.Data.Has(0, 6 + Count * 2) and WouldMatch(Glyphs, Count, S.Data.Data + 8, kMatchCoverage, S.Data);
      end;
      kChainContext3:
        Result := ReadChainRule(S.Data, 2, True, R) and
          (not ZeroContext or ((R.BacktrackCount = 0) and (R.LookaheadCount = 0))) and
          WouldMatch(Glyphs, R.InputCount, S.Data.Data + R.InputAt, kMatchCoverage, S.Data);
    end;
  end;

var I: LongInt;
begin
  Lookup := Face.Gsub.Lookup(LookupIndex);
  { the digest says quickly that it can't be }
  if (Lookup = nil) or (Length(Glyphs) = 0) or not Lookup.Digest.MayHave(Glyphs[0]) then Exit(False);
  for I := 0 to High(Lookup.Subtables) do
    if Would(Lookup.Subtables[I]) then Exit(True);
  Result := False;
end;

{ ---------------------------------------------------- before and after --- }

{ all glyphs get their class before the first lookup }
procedure HbSubstituteStart(Font: THbFont; Buffer: THarfBuzzBuffer);
var I: LongInt; Gdef: THbGdef;
begin
  Gdef := Font.Face.Gdef;
  for I := 0 to Buffer.Len - 1 do
  begin
    Buffer.Info[I].GlyphProps := Gdef.GlyphProps(Buffer.Info[I].Codepoint);
    Buffer.Info[I].LigProps := 0;
  end;
end;

{ nothing hangs on anything yet }
procedure HbPositionStart(Buffer: THarfBuzzBuffer);
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do
  begin
    Buffer.Pos[I].AttachChain := 0;
    Buffer.Pos[I].AttachType := 0;
  end;
end;

{ a glyph goes where the one goes that it hangs on }
procedure PropagateAttachmentOffsets(P: PHbGlyphPosition; Len, I: LongInt; Direction: THbDirection;
  NestingLevel: LongInt);
var J, K: LongInt; AttachType: Byte;
begin
  J := I + P[I].AttachChain;
  AttachType := P[I].AttachType;
  P[I].AttachChain := 0;
  if (J < 0) or (J >= Len) or (NestingLevel = 0) then Exit;
  { the one that it hangs on may hang on another one itself }
  if P[J].AttachChain <> 0 then PropagateAttachmentOffsets(P, Len, J, Direction, NestingLevel - 1);
  { joined letters only move across the line }
  if AttachType and kAttachCursive <> 0 then
  begin
    if HbIsHorizontal(Direction) then Inc(P[I].YOffset, P[J].YOffset) else Inc(P[I].XOffset, P[J].XOffset);
    Exit;
  end;
  Inc(P[I].XOffset, P[J].XOffset);
  Inc(P[I].YOffset, P[J].YOffset);
  { back over what is between them }
  if J < I then
  begin
    { the pen has gone on since then, so that has to be taken back }
    if HbIsForward(Direction) then
      for K := J to I - 1 do
      begin
        Dec(P[I].XOffset, P[K].XAdvance);
        Dec(P[I].YOffset, P[K].YAdvance);
      end
    else
      for K := J + 1 to I do
      begin
        Inc(P[I].XOffset, P[K].XAdvance);
        Inc(P[I].YOffset, P[K].YAdvance);
      end;
  end
  else if HbIsForward(Direction) then
    for K := I to J - 1 do
    begin
      Inc(P[I].XOffset, P[K].XAdvance);
      Inc(P[I].YOffset, P[K].YAdvance);
    end
  else
    for K := I + 1 to J do
    begin
      Dec(P[I].XOffset, P[K].XAdvance);
      Dec(P[I].YOffset, P[K].YAdvance);
    end;
end;

{ the last step of positioning: moves marks to their letters }
procedure HbPositionFinishOffsets(Buffer: THarfBuzzBuffer);
var I: LongInt;
begin
  { no glyph hangs on another }
  if not (kHbHasGposAttachment in Buffer.Scratch) then Exit;
  { in the order in which the letters are read }
  if HbIsForward(Buffer.Direction) then
  begin
    for I := 0 to Buffer.Len - 1 do
      if Buffer.Pos[I].AttachChain <> 0 then
        PropagateAttachmentOffsets(Buffer.Pos, Buffer.Len, I, Buffer.Direction, kMaxNestingLevel);
  end
  { for the other directions from the end }
  else
    for I := Buffer.Len - 1 downto 0 do
      if Buffer.Pos[I].AttachChain <> 0 then
        PropagateAttachmentOffsets(Buffer.Pos, Buffer.Len, I, Buffer.Direction, kMaxNestingLevel);
end;

end.
