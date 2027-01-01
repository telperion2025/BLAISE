{ harfbuzz.buffer - the characters that are to be shaped, and then the glyphs
  that they became and where those go. After HarfBuzz d639197ed529's
  src/hb-buffer.h, hb-buffer.hh, hb-buffer.cc, hb-set-digest.hh and parts of
  hb-ot-layout.hh, which Chromium 150 has. Copyright 1998-2004 David Turner and
  Werner Lemberg, 2004-2015 Red Hat, Inc., Google, Inc. and others. Pascal
  version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt.

  What is different here:
  - The functions for one glyph, such as _hb_glyph_info_is_mark, are methods of
    THbGlyphInfo.
  - Its two spare numbers have a name for each use, and it is not checked who
    uses them.
  - What Chromium doesn't use is left out: adding one buffer to another, writing
    a buffer as text and reading it, comparing two, messages. }
unit harfbuzz.buffer;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode;

const
  { of a glyph's mask, when all is done }
  kHbUnsafeToBreak = 1;
  kHbUnsafeToConcat = 2;
  kHbSafeToInsertTatweel = 4;
  kHbGlyphFlagsDefined = 7;

  { THbGlyphInfo.GlyphProps: the first three are as in a lookup's flags }
  kHbBaseGlyph = $02;
  kHbLigature = $04;
  kHbMark = $08;
  kHbSubstituted = $10;
  kHbLigated = $20;
  kHbMultiplied = $40;
  kHbPreserve = kHbSubstituted or kHbLigated or kHbMultiplied;

  { THbGlyphInfo.UnicodeProps: the category, and these. Above them the
    combining class of a mark, or the THbSpace of a space }
  kHbCategoryMask = $1F;
  kHbIgnorable = $20;
  kHbHidden = $40;
  kHbContinuation = $80;
  kHbZwj = $100;
  kHbZwnj = $200;
  kHbVariationSelector = $400;

type
  { which clusters are put together: a cluster is the characters whose glyphs
    cannot be told apart }
  THbClusterLevel = (kHbMonotoneGraphemes, kHbMonotoneCharacters, kHbCharacters, kHbGraphemes);
  THbContentType = (kHbNoContent, kHbUnicode, kHbGlyphs);

  THbBufferFlag = (kHbBeginningOfText, kHbEndOfText, kHbPreserveDefaultIgnorables, kHbRemoveDefaultIgnorables,
    kHbDoNotInsertDottedCircle, kHbProduceUnsafeToConcat, kHbProduceSafeToInsertTatweel);
  THbBufferFlags = set of THbBufferFlag;

  { what there is in the text, so that the rest need not be looked for }
  THbScratchFlag = (kHbHasFractionSlash, kHbHasDefaultIgnorables, kHbHasSpaceFallback, kHbHasGposAttachment, kHbHasCgj,
    kHbHasBrokenSyllable, kHbHasVariationSelectorFallback, kHbHasContinuations, kHbShaper0, kHbShaper1);
  THbScratchFlags = set of THbScratchFlag;

  { says quickly that something is not in a set }
  THbDigest = record
    Masks: array[0..2] of QWord;
    procedure Clear; inline;
    procedure Fill; inline;
    procedure Add(G: LongWord); inline;
    procedure AddRange(A, B: LongWord);
    { three masks of 64 bits, each made of other bits of the number }
    procedure AddDigest(const D: THbDigest); inline;
    function MayHave(G: LongWord): Boolean; inline;
    function MayIntersect(const D: THbDigest): Boolean; inline;
  end;

  { one character, and later one glyph }
  PHbGlyphInfo = ^THbGlyphInfo;
  THbGlyphInfo = packed record
    { a character, later a glyph }
    Codepoint: LongWord;
    Mask: LongWord;
    { where in the text the first of its characters is }
    Cluster: LongWord;
    case Byte of
      0: (
        GlyphProps: Word;
        LigProps: Byte;
        Syllable: Byte;
        UnicodeProps: Word;
        case Byte of
          0: (
            { two bytes for the shaper }
            ShaperCategory: Byte;
            ShaperAuxiliary: Byte
          );
          1: (ShaperWord: Word);
      );
      { while characters are taken apart and put together }
      1: (NormalizerGlyph: LongWord);
      2: (
        { the same place, but not the props of the glyph }
        Unused: LongWord;
        Unused2: Word;
      );
  end;

  { the bits in the fields above have names here }
  THbGlyphInfoHelper = record helper for THbGlyphInfo
    function Category: Byte; inline;
    procedure SetCategory(Value: Byte); inline;
    function IsUnicodeMark: Boolean; inline;
    function CombiningClass: Byte; inline;
    procedure SetCombiningClass(Value: Byte); inline;
    { which kind of space it is, for fonts that lack it }
    function IsUnicodeSpace: Boolean; inline;
    function SpaceFallback: THbSpace; inline;
    procedure SetSpaceFallback(Value: THbSpace); inline;
    { characters that choose another form, like the one for emoji }
    function IsVariationSelector: Boolean; inline;
    procedure SetVariationSelector(Customize: Boolean);
    { it is not shown, as the sign for a soft hyphen }
    function IsDefaultIgnorable: Boolean; inline;
    procedure ClearDefaultIgnorable; inline;
    function IsHidden: Boolean; inline;
    procedure Unhide; inline;
    { it goes on with the character before it }
    function IsContinuation: Boolean; inline;
    procedure ClearContinuation; inline;
    function IsUnicodeFormat: Boolean; inline;
    { the two that join letters or keep them apart }
    function IsZwnj: Boolean; inline;
    function IsZwj: Boolean; inline;

    { which ligature it is, or belongs to, and as which component }
    procedure SetLigPropsForLigature(LigId, Components: LongWord); inline;
    procedure SetLigPropsForMark(LigId, Component: LongWord); inline;
    procedure SetLigPropsForComponent(Component: LongWord); inline;
    function LigId: LongWord; inline;
    function LigComponent: LongWord; inline;
    { of how many parts the ligature is }
    function LigComponentCount: LongWord; inline;
    function LigatedInternally: Boolean; inline;

    { what the font says that it is, or a guess }
    function IsBaseGlyph: Boolean; inline;
    function IsLigature: Boolean; inline;
    function IsMark: Boolean; inline;
    { what has happened to it so far }
    function Substituted: Boolean; inline;
    function Ligated: Boolean; inline;
    function Multiplied: Boolean; inline;
    function LigatedAndDidntMultiply: Boolean; inline;
    procedure ClearLigatedAndMultiplied; inline;
    procedure ClearSubstituted; inline;
  end;

  { where a glyph goes }
  PHbGlyphPosition = ^THbGlyphPosition;
  THbGlyphPosition = packed record
    XAdvance, YAdvance, XOffset, YOffset: LongInt;
    { while glyphs are placed: how far away the one is that it goes with, and how }
    AttachChain: SmallInt;
    AttachType: Byte;
    Unused: Byte;
  end;

  { whether B belongs to the same group as A, which is before it }
  THbGroupFunction = function(const A, B: THbGlyphInfo): Boolean;
  { for sorting: below 0 if A comes first }
  THbCompareFunction = function(const A, B: THbGlyphInfo): LongInt;
  THbFilterFunction = function(const Info: THbGlyphInfo): Boolean;

  THarfBuzzBuffer = class
  { how much text before and after is kept, as letters may join with it }
  public const
    kContextLength = 5;
  private
    { the same memory serves for the output when it grows larger than the
      input }
    FPos: PHbGlyphPosition;
    FAllocated: LongInt;
    function Enlarge(Size: LongInt): Boolean;
    function ShiftForward(Count: LongInt): Boolean;
    procedure MergeClustersImpl(Start, End_: LongInt);
    procedure MergeOutClustersImpl(Start, End_: LongInt);
    procedure SetInfoFlags(Infos: PHbGlyphInfo; Start, End_: LongInt; Cluster, Flags: LongWord);
    function FindMinCluster(Infos: PHbGlyphInfo; Start, End_: LongInt; Cluster: LongWord): LongWord;
    procedure SetGlyphFlags(Flags: LongWord; Start, End_: LongInt; Interior, FromOutBuffer: Boolean);
    { the one that is read now }
    function GetCur(I: LongInt): PHbGlyphInfo; inline;
  public
    Flags: THbBufferFlags;
    ClusterLevel: THbClusterLevel;
    { what becomes of an invisible character: this glyph, or 0 for a space }
    Invisible: LongWord;
    NotFound: LongWord;
    { $FFFFFFFF: variation selectors that the font doesn't know are left out }
    NotFoundVariationSelector: LongWord;
    ContentType: THbContentType;
    Direction: THbDirection;
    Script: THbScript;
    Language: RawByteString;

    { False: there was no memory, or too much work }
    Successful: Boolean;
    HaveOutput, HavePositions: Boolean;
    { glyphs are read from Info at Idx and written to OutInfo at OutLen. The two
      are the same memory as long as no more was written than read }
    Idx, Len, OutLen: LongInt;
    Info, OutInfo: PHbGlyphInfo;
    { what is before the text, backwards, and after it }
    Context: array[0..1, 0..kContextLength - 1] of LongWord;
    ContextLen: array[0..1] of LongInt;
    Digest: THbDigest;
    Serial: Byte;
    RandomState: LongWord;
    Scratch: THbScratchFlags;
    MaxLen, MaxOps: LongInt;

    constructor Create;
    destructor Destroy; override;
    { as new; ClearContents keeps the settings }
    procedure Reset;
    procedure ClearContents;
    { the limits of the work for this text }
    procedure Enter;
    procedure Leave;

    procedure Add(Codepoint, Cluster: LongWord);
    { the characters from Start on, Count of them; those around them are the context }
    procedure AddUtf16(Text: PWideChar; Length_, Start, Count: LongInt);
    procedure AddLatin1(Text: PByte; Length_, Start, Count: LongInt);
    procedure GuessSegmentProperties;

    function Ensure(Size: LongInt): Boolean; inline;
    function MakeRoomFor(CountIn, CountOut: LongInt): Boolean;
    procedure ClearOutput;
    procedure ClearPositions;
    { what was written becomes what is read }
    function Sync: Boolean;
    function SyncSoFar: LongInt;
    { go to where I glyphs have been written }
    function MoveTo(I: LongInt): Boolean;
    { how many are before the current one }
    function BacktrackLen: LongInt; inline;
    function LookaheadLen: LongInt; inline;
    { for the ligatures of a text }
    function NextSerial: Byte;
    function AllocateLigId: Byte;

    { reading and writing at once: takes some glyphs and writes others }
    function ReplaceGlyphs(CountIn, CountOut: LongInt; Glyphs: PLongWord): Boolean;
    function ReplaceGlyph(Glyph: LongWord): Boolean; inline;
    function OutputGlyph(Glyph: LongWord): Boolean; inline;
    function OutputInfo(const Item: THbGlyphInfo): Boolean;
    { copies one glyph as it is }
    function NextGlyph: Boolean;
    function NextGlyphs(N: LongInt): Boolean;
    procedure SkipGlyph; inline;
    { drops one, and gives its cluster to a neighbour }
    procedure DeleteGlyph;
    procedure DeleteGlyphsInPlace(Filter: THbFilterFunction);

    { which features are on for a glyph }
    procedure ResetMasks(Mask: LongWord);
    procedure AddMasks(Mask: LongWord);
    procedure SetMasks(Value, Mask, ClusterStart, ClusterEnd: LongWord);

    { turned round, for text from right to left }
    procedure ReverseRange(Start, End_: LongInt);
    procedure Reverse;
    { the groups in the other order, but each the same in itself }
    procedure ReverseGroups(Group: THbGroupFunction; MergeClusters_: Boolean = False);
    procedure ReverseClusters;
    { where a group ends that begins here }
    function GroupEnd(Start: LongInt; Group: THbGroupFunction): LongInt;
    function GraphemeEnd(Start: LongInt): LongInt;
    function ClusterEnd(Start: LongInt): LongInt;
    function SyllableEnd(Start: LongInt): LongInt;
    procedure Sort(Start, End_: LongInt; Compare: THbCompareFunction);

    { makes one cluster of several, as they can't be taken apart any more }
    procedure MergeClusters(Start, End_: LongInt);
    procedure MergeGraphemeClusters(Start, End_: LongInt);
    procedure MergeOutClusters(Start, End_: LongInt);
    procedure MergeOutGraphemeClusters(Start, End_: LongInt);
    { a line may not be broken here without shaping it again }
    procedure UnsafeToBreak(Start: LongInt = 0; End_: LongInt = MaxInt);
    procedure SafeToInsertTatweel(Start: LongInt = 0; End_: LongInt = MaxInt);
    procedure UnsafeToConcat(Start: LongInt = 0; End_: LongInt = MaxInt);
    procedure UnsafeToBreakFromOutBuffer(Start: LongInt; End_: LongInt = MaxInt);
    procedure UnsafeToConcatFromOutBuffer(Start: LongInt; End_: LongInt = MaxInt);
    procedure ClearGlyphFlags(Mask: LongWord);

    { UnicodeProps of Item, from its character }
    procedure SetUnicodeProps(var Item: THbGlyphInfo);
    procedure SetContinuation(var Item: THbGlyphInfo); inline;
    procedure UpdateDigest;
    { only once there are positions }
    property Pos: PHbGlyphPosition read FPos;
    { the one to be read, and those after it }
    property Cur[I: LongInt]: PHbGlyphInfo read GetCur;
  end;

{ a letter with its marks }
function HbGraphemeGroup(const A, B: THbGlyphInfo): Boolean;

implementation

uses icu.uchar, icu.uscript;

{ how much larger a text may get, so that a bad font can't fill the memory }
const
  kMaxLenFactor = 256;
  kMaxLenMin = 65536;
  kMaxLenDefault = $3FFFFFFF;
  { how much work may be done, for the same reason }
  kMaxOpsFactor = 4096;
  kMaxOpsMin = 65536;
  kMaxOpsDefault = $1FFFFFFF;

  { the bit that says that it is the ligature itself }
  kIsLigBase = $10;
  kInfoSize = SizeOf(THbGlyphInfo);

{$if SizeOf(THbGlyphInfo) <> SizeOf(THbGlyphPosition)}
  {$error they share memory}
{$endif}

{ THbDigest }

{ nothing is in it }
procedure THbDigest.Clear;
begin
  Masks[0] := 0;
  Masks[1] := 0;
  Masks[2] := 0;
end;

{ everything may be in it }
procedure THbDigest.Fill;
begin
  Masks[0] := QWord(-1);
  Masks[1] := QWord(-1);
  Masks[2] := QWord(-1);
end;

{ sets one bit in each mask }
procedure THbDigest.Add(G: LongWord);
begin
  { three sets of 64 bits, each made of other bits of the number }
  Masks[0] := Masks[0] or QWord(1) shl (G shr 4 and 63);
  Masks[1] := Masks[1] or QWord(1) shl (G and 63);
  Masks[2] := Masks[2] or QWord(1) shl (G shr 6 and 63);
end;

procedure THbDigest.AddRange(A, B: LongWord);
const Shifts: array[0..2] of Byte = (4, 0, 6);
var I: LongInt; MA, MB: QWord;
begin
  { a range as long as that touches all bits }
  for I := 0 to 2 do
    if B shr Shifts[I] - A shr Shifts[I] >= 63 then Masks[I] := QWord(-1)
    else begin
      MA := QWord(1) shl (A shr Shifts[I] and 63);
      MB := QWord(1) shl (B shr Shifts[I] and 63);
      { all bits from the one to the other, also when they begin again }
      Masks[I] := Masks[I] or (MB + (MB - MA) - Ord(MB < MA));
    end;
end;

procedure THbDigest.AddDigest(const D: THbDigest);
begin
  Masks[0] := Masks[0] or D.Masks[0];
  Masks[1] := Masks[1] or D.Masks[1];
  Masks[2] := Masks[2] or D.Masks[2];
end;

function THbDigest.MayHave(G: LongWord): Boolean;
begin
  { only if it may be in all three }
  Result := (Masks[0] shr (G shr 4 and 63)) and (Masks[1] shr (G and 63)) and (Masks[2] shr (G shr 6 and 63)) and 1 <>
    0;
end;

function THbDigest.MayIntersect(const D: THbDigest): Boolean;
begin
  Result := (Masks[0] and D.Masks[0] <> 0) and (Masks[1] and D.Masks[1] <> 0) and (Masks[2] and D.Masks[2] <> 0);
end;

{ THbGlyphInfo }

function THbGlyphInfoHelper.Category: Byte;
begin
  Result := UnicodeProps and kHbCategoryMask;
end;

{ the category is in the lower five bits }
procedure THbGlyphInfoHelper.SetCategory(Value: Byte);
begin
  UnicodeProps := Value or UnicodeProps and ($FF and not kHbCategoryMask);
end;

function THbGlyphInfoHelper.IsUnicodeMark: Boolean;
begin
  Result := IsMarkCategory(TCharCategory(Category));
end;

{ only marks have one }
function THbGlyphInfoHelper.CombiningClass: Byte;
begin
  { only marks have one }
  if IsUnicodeMark then Result := UnicodeProps shr 8 else Result := 0;
end;

procedure THbGlyphInfoHelper.SetCombiningClass(Value: Byte);
begin
  { the upper byte }
  if IsUnicodeMark then UnicodeProps := Value shl 8 or UnicodeProps and $FF;
end;

function THbGlyphInfoHelper.IsUnicodeSpace: Boolean;
begin
  Result := Category = Ord(TCharCategory.SpaceSeparator);
end;

{ spaces use the same bits for something else }
function THbGlyphInfoHelper.SpaceFallback: THbSpace;
begin
  if IsUnicodeSpace then Result := THbSpace(UnicodeProps shr 8) else Result := kNotSpace;
end;

procedure THbGlyphInfoHelper.SetSpaceFallback(Value: THbSpace);
begin
  if IsUnicodeSpace then UnicodeProps := Ord(Value) shl 8 or UnicodeProps and $FF;
end;

{ one of those from FE00 to FE0F and the like }
function THbGlyphInfoHelper.IsVariationSelector: Boolean;
begin
  Result := IsUnicodeFormat and (UnicodeProps and kHbVariationSelector <> 0);
end;

procedure THbGlyphInfoHelper.SetVariationSelector(Customize: Boolean);
begin
  if Customize then
  begin
    { it is then treated as a character that only says something about others }
    SetCategory(Ord(TCharCategory.FormatChar));
    UnicodeProps := UnicodeProps or kHbVariationSelector;
  end
  else
    { it was a mark before }
    SetCategory(Ord(TCharCategory.NonSpacingMark));
end;

function THbGlyphInfoHelper.IsDefaultIgnorable: Boolean;
begin
  { what a rule has put there is not left out }
  Result := (UnicodeProps and kHbIgnorable <> 0) and not Substituted;
end;

{ for one that shall be shown after all }
procedure THbGlyphInfoHelper.ClearDefaultIgnorable;
begin
  UnicodeProps := UnicodeProps and not kHbIgnorable;
end;

function THbGlyphInfoHelper.IsHidden: Boolean;
begin
  Result := UnicodeProps and kHbHidden <> 0;
end;

procedure THbGlyphInfoHelper.Unhide;
begin
  UnicodeProps := UnicodeProps and not kHbHidden;
end;

function THbGlyphInfoHelper.IsContinuation: Boolean;
begin
  Result := UnicodeProps and kHbContinuation <> 0;
end;

procedure THbGlyphInfoHelper.ClearContinuation;
begin
  UnicodeProps := UnicodeProps and not kHbContinuation;
end;

function THbGlyphInfoHelper.IsUnicodeFormat: Boolean;
begin
  Result := Category = Ord(TCharCategory.FormatChar);
end;

{ zero width non-joiner }
function THbGlyphInfoHelper.IsZwnj: Boolean;
begin
  Result := IsUnicodeFormat and (UnicodeProps and kHbZwnj <> 0);
end;

{ zero width joiner }
function THbGlyphInfoHelper.IsZwj: Boolean;
begin
  Result := IsUnicodeFormat and (UnicodeProps and kHbZwj <> 0);
end;

{ three bits for the number of the ligature }
procedure THbGlyphInfoHelper.SetLigPropsForLigature(LigId, Components: LongWord);
begin
  { the number, that it is the ligature itself, and of how many parts it is }
  LigProps := LigId shl 5 or kIsLigBase or Components and $F;
end;

{ a mark knows on which part it hangs }
procedure THbGlyphInfoHelper.SetLigPropsForMark(LigId, Component: LongWord);
begin
  LigProps := LigId shl 5 or Component and $F;
end;

{ one of several glyphs that were made of one }
procedure THbGlyphInfoHelper.SetLigPropsForComponent(Component: LongWord);
begin
  SetLigPropsForMark(0, Component);
end;

function THbGlyphInfoHelper.LigId: LongWord;
begin
  Result := LigProps shr 5;
end;

function THbGlyphInfoHelper.LigatedInternally: Boolean;
begin
  Result := LigProps and kIsLigBase <> 0;
end;

function THbGlyphInfoHelper.LigComponent: LongWord;
begin
  { the ligature itself is not a part }
  if LigatedInternally then Result := 0 else Result := LigProps and $F;
end;

function THbGlyphInfoHelper.LigComponentCount: LongWord;
begin
  { all but ligatures count as one }
  if IsLigature and LigatedInternally then Result := LigProps and $F else Result := 1;
end;

function THbGlyphInfoHelper.IsBaseGlyph: Boolean;
begin
  Result := GlyphProps and kHbBaseGlyph <> 0;
end;

function THbGlyphInfoHelper.IsLigature: Boolean;
begin
  Result := GlyphProps and kHbLigature <> 0;
end;

function THbGlyphInfoHelper.IsMark: Boolean;
begin
  Result := GlyphProps and kHbMark <> 0;
end;

function THbGlyphInfoHelper.Substituted: Boolean;
begin
  Result := GlyphProps and kHbSubstituted <> 0;
end;

function THbGlyphInfoHelper.Ligated: Boolean;
begin
  Result := GlyphProps and kHbLigated <> 0;
end;

function THbGlyphInfoHelper.Multiplied: Boolean;
begin
  Result := GlyphProps and kHbMultiplied <> 0;
end;

{ a ligature that was not taken apart again }
function THbGlyphInfoHelper.LigatedAndDidntMultiply: Boolean;
begin
  Result := GlyphProps and (kHbLigated or kHbMultiplied) = kHbLigated;
end;

procedure THbGlyphInfoHelper.ClearLigatedAndMultiplied;
begin
  GlyphProps := GlyphProps and not (kHbLigated or kHbMultiplied);
end;

procedure THbGlyphInfoHelper.ClearSubstituted;
begin
  GlyphProps := GlyphProps and not kHbSubstituted;
end;

{ these three say what a group is }
function HbGraphemeGroup(const A, B: THbGlyphInfo): Boolean;
begin
  Result := B.IsContinuation;
end;

function ClusterGroup(const A, B: THbGlyphInfo): Boolean;
begin
  Result := A.Cluster = B.Cluster;
end;

function SyllableGroup(const A, B: THbGlyphInfo): Boolean;
begin
  Result := A.Syllable = B.Syllable;
end;

{ THarfBuzzBuffer }

{ as large as it may get, until the text is known }
constructor THarfBuzzBuffer.Create;
begin
  MaxLen := kMaxLenDefault;
  MaxOps := kMaxOpsDefault;
  Reset;
end;

destructor THarfBuzzBuffer.Destroy;
begin
  { both pieces, which are always of the same size }
  FreeMem(Info);
  FreeMem(FPos);
  inherited;
end;

{ back to what a new one is }
procedure THarfBuzzBuffer.Reset;
begin
  Flags := [];
  ClusterLevel := kHbMonotoneGraphemes;
  { the space, or 0, for what is not to be seen }
  Invisible := 0;
  NotFound := 0;
  NotFoundVariationSelector := $FFFFFFFF;
  ClearContents;
end;

{ the memory stays }
procedure THarfBuzzBuffer.ClearContents;
begin
  ContentType := kHbNoContent;
  Direction := kHbInvalidDirection;
  Script := kHbInvalidScript;
  Language := '';
  { False after an error. Then nothing more is done }
  Successful := True;
  HaveOutput := False;
  HavePositions := False;
  Idx := 0;
  Len := 0;
  OutLen := 0;
  { written where it is read, for as long as that works }
  OutInfo := Info;
  ContextLen[0] := 0;
  ContextLen[1] := 0;
  Serial := 0;
  RandomState := 1;
  Scratch := [];
end;

procedure THarfBuzzBuffer.Enter;
begin
  Serial := 0;
  Scratch := [];
  { a font may make the text longer without end, so there is a limit }
  if Len <= MaxInt div kMaxLenFactor then
  begin
    MaxLen := Len * kMaxLenFactor;
    if MaxLen < kMaxLenMin then MaxLen := kMaxLenMin;
  end;
  { and one for the work }
  if Len <= MaxInt div kMaxOpsFactor then
  begin
    MaxOps := Len * kMaxOpsFactor;
    if MaxOps < kMaxOpsMin then MaxOps := kMaxOpsMin;
  end;
end;

{ the limits are only for one text }
procedure THarfBuzzBuffer.Leave;
begin
  MaxLen := kMaxLenDefault;
  MaxOps := kMaxOpsDefault;
  Serial := 0;
end;

function THarfBuzzBuffer.Enlarge(Size: LongInt): Boolean;
var Separate: Boolean; N: Int64;
begin
  { too long, or something went wrong before }
  if (Size > MaxLen) or not Successful then
  begin
    Successful := False;
    Exit(False);
  end;
  { whether the output is in the other piece }
  Separate := OutInfo <> Info;
  N := FAllocated;
  { a half more each time }
  while Size >= N do Inc(N, N shr 1 + 32);
  { both are as long, so that they can change places }
  ReallocMem(FPos, N * kInfoSize);
  ReallocMem(Info, N * kInfoSize);
  { the memory may be somewhere else now }
  if Separate then OutInfo := PHbGlyphInfo(FPos) else OutInfo := Info;
  FAllocated := N;
  Result := True;
end;

function THarfBuzzBuffer.Ensure(Size: LongInt): Boolean;
begin
  Result := (Size = 0) or (Size < FAllocated) or Enlarge(Size);
end;

{ If more is written than read, it goes to the memory of the positions }
function THarfBuzzBuffer.MakeRoomFor(CountIn, CountOut: LongInt): Boolean;
begin
  if not Ensure(OutLen + CountOut) then Exit(False);
  { more would be written than was read }
  if (OutInfo = Info) and (OutLen + CountOut > Idx + CountIn) then
  begin
    Assert(HaveOutput);
    { from now on the output goes to the memory for the positions }
    OutInfo := PHbGlyphInfo(FPos);
    Move(Info^, OutInfo^, OutLen * kInfoSize);
  end;
  Result := True;
end;

{ makes room before the text that is still to be read }
function THarfBuzzBuffer.ShiftForward(Count: LongInt): Boolean;
begin
  Assert(HaveOutput);
  if not Ensure(Len + Count) then Exit(False);
  { a lot is moved, so it counts as work }
  Dec(MaxOps, Len - Idx);
  if MaxOps < 0 then
  begin
    Successful := False;
    Exit(False);
  end;
  { all that is still to be read }
  Move(Info[Idx], Info[Idx + Count], (Len - Idx) * kInfoSize);
  if Idx + Count > Len then FillChar(Info[Len], (Idx + Count - Len) * kInfoSize, 0);
  Inc(Len, Count);
  Inc(Idx, Count);
  Result := True;
end;

{ one character more at the end }
procedure THarfBuzzBuffer.Add(Codepoint, Cluster: LongWord);
begin
  if not Ensure(Len + 1) then Exit;
  FillChar(Info[Len], kInfoSize, 0);
  Info[Len].Codepoint := Codepoint;
  { the place in the text it came from }
  Info[Len].Cluster := Cluster;
  Inc(Len);
  { what comes after isn't known any more }
  ContextLen[1] := 0;
  ContentType := kHbUnicode;
end;

{ half a pair of surrogates becomes U+FFFD }
function ReadUtf16(Text: PWideChar; var I: LongInt; End_: LongInt): LongWord;
begin
  Result := Ord(Text[I]);
  Inc(I);
  { most characters are alone }
  if (Result < $D800) or (Result > $DFFF) then Exit;
  { the first half of a pair, with the second after it }
  if (Result < $DC00) and (I < End_) and (Ord(Text[I]) and $FC00 = $DC00) then
  begin
    Result := (Result - $D800) shl 10 + (Ord(Text[I]) - $DC00) + $10000;
    Inc(I);
  end
  { a half without the other one }
  else
    Result := $FFFD;
end;

{ the same, going to the left }
function ReadUtf16Backwards(Text: PWideChar; var I: LongInt): LongWord;
begin
  Dec(I);
  Result := Ord(Text[I]);
  if (Result < $D800) or (Result > $DFFF) then Exit;
  { the second half of a pair, with the first before it }
  if (Result >= $DC00) and (I > 0) and (Ord(Text[I - 1]) and $FC00 = $D800) then
  begin
    Dec(I);
    Result := (Ord(Text[I]) - $D800) shl 10 + (Result - $DC00) + $10000;
  end
  else
    Result := $FFFD;
end;

procedure THarfBuzzBuffer.AddUtf16(Text: PWideChar; Length_, Start, Count: LongInt);
var I, From, End_: LongInt; C: LongWord;
begin
  { pairs of surrogates become one character }
  if not Ensure(Len + Count div 2) then Exit;
  { what is before the text, as letters may join with it }
  if (Len = 0) and (Start > 0) then
  begin
    ContextLen[0] := 0;
    I := Start;
    while (I > 0) and (ContextLen[0] < kContextLength) do
    begin
      Context[0, ContextLen[0]] := ReadUtf16Backwards(Text, I);
      Inc(ContextLen[0]);
    end;
  end;
  I := Start;
  { the text itself, where a pair becomes one character }
  End_ := Start + Count;
  while I < End_ do
  begin
    From := I;
    C := ReadUtf16(Text, I, End_);
    Add(C, From);
  end;
  { what is after the text }
  ContextLen[1] := 0;
  while (I < Length_) and (ContextLen[1] < kContextLength) do
  begin
    Context[1, ContextLen[1]] := ReadUtf16(Text, I, Length_);
    Inc(ContextLen[1]);
  end;
  ContentType := kHbUnicode;
end;

procedure THarfBuzzBuffer.AddLatin1(Text: PByte; Length_, Start, Count: LongInt);
var I: LongInt;
begin
  if not Ensure(Len + Count) then Exit;
  { the text before it, one byte for each character }
  if (Len = 0) and (Start > 0) then
  begin
    ContextLen[0] := 0;
    while (Start - ContextLen[0] > 0) and (ContextLen[0] < kContextLength) do
    begin
      Context[0, ContextLen[0]] := Text[Start - ContextLen[0] - 1];
      Inc(ContextLen[0]);
    end;
  end;
  for I := Start to Start + Count - 1 do Add(Text[I], I);
  { the text after it }
  ContextLen[1] := 0;
  I := Start + Count;
  while (I < Length_) and (ContextLen[1] < kContextLength) do
  begin
    Context[1, ContextLen[1]] := Text[I];
    Inc(ContextLen[1]);
    Inc(I);
  end;
  ContentType := kHbUnicode;
end;

{ what the caller didn't say }
procedure THarfBuzzBuffer.GuessSegmentProperties;
var I: LongInt; S: THbScript;
begin
  { the first letter that belongs to a script says which one it is }
  if Script = kHbInvalidScript then
    for I := 0 to Len - 1 do
    begin
      S := HbScriptOf(uscript_getScript(Info[I].Codepoint));
      { spaces and signs belong to no script }
      if (S = kHbCommonScript) or (S = kHbInheritedScript) or (S = kHbUnknownScript) then Continue;
      Script := S;
      Break;
    end;
  if Direction = kHbInvalidDirection then
  begin
    Direction := HbHorizontalDirection(Script);
    { most scripts go from left to right }
    if Direction = kHbInvalidDirection then Direction := kHbLtr;
  end;
end;

{ for the next pass over the text }
procedure THarfBuzzBuffer.ClearOutput;
begin
  HaveOutput := True;
  HavePositions := False;
  Idx := 0;
  OutLen := 0;
  { written where it is read, for as long as that works }
  OutInfo := Info;
end;

procedure THarfBuzzBuffer.ClearPositions;
begin
  HaveOutput := False;
  HavePositions := True;
  OutLen := 0;
  OutInfo := Info;
  { all of them at 0 }
  if Len > 0 then FillChar(FPos^, Len * kInfoSize, 0);
end;

function THarfBuzzBuffer.Sync: Boolean;
begin
  Assert(HaveOutput);
  { what was not read is taken as it is }
  Result := Successful and NextGlyphs(Len - Idx);
  if Result then
  begin
    { the two pieces of memory change places }
    if OutInfo <> Info then
    begin
      FPos := PHbGlyphPosition(Info);
      Info := OutInfo;
    end;
    { what was written is the text now }
    Len := OutLen;
  end;
  HaveOutput := False;
  OutLen := 0;
  { both are the same again }
  OutInfo := Info;
  Idx := 0;
end;

{ brings the output back into the text in the middle of a pass }
function THarfBuzzBuffer.SyncSoFar: LongInt;
var HadOutput: Boolean; OutI, I, OldIdx: LongInt;
begin
  HadOutput := HaveOutput;
  { as far as it was written, as reading goes on from there }
  OutI := OutLen;
  I := Idx;
  OldIdx := Idx;
  if Sync then Idx := OutI else Idx := I;
  if HadOutput then
  begin
    HaveOutput := True;
    OutLen := Idx;
  end;
  Result := Idx - OldIdx;
end;

{ goes to another place in the output }
function THarfBuzzBuffer.MoveTo(I: LongInt): Boolean;
var Count: LongInt;
begin
  { nothing is written, so it is only another place }
  if not HaveOutput then
  begin
    Assert(I <= Len);
    Idx := I;
    Exit(True);
  end;
  if not Successful then Exit(False);
  Assert(I <= OutLen + (Len - Idx));
  { on: what is in between is taken as it is }
  if OutLen < I then
  begin
    Count := I - OutLen;
    if not MakeRoomFor(Count, Count) then Exit(False);
    Move(Info[Idx], OutInfo[OutLen], Count * kInfoSize);
    Inc(Idx, Count);
    Inc(OutLen, Count);
  end
  else if OutLen > I then
  begin
    { back: what was written is to be read again }
    Count := OutLen - I;
    { there is no room before the text that is still to be read }
    if (Idx < Count) and not ShiftForward(Count - Idx) then Exit(False);
    { glyphs go back from the output to the input }
    Dec(Idx, Count);
    Dec(OutLen, Count);
    Move(OutInfo[OutLen], Info[Idx], Count * kInfoSize);
  end;
  Result := True;
end;

{ without output the text before is still in Info }
function THarfBuzzBuffer.BacktrackLen: LongInt;
begin
  if HaveOutput then Result := OutLen else Result := Idx;
end;

function THarfBuzzBuffer.LookaheadLen: LongInt;
begin
  Result := Len - Idx;
end;

{ from the one that is read next }
function THarfBuzzBuffer.GetCur(I: LongInt): PHbGlyphInfo;
begin
  Result := @Info[Idx + I];
end;

function THarfBuzzBuffer.NextSerial: Byte;
begin
  Inc(Serial);
  { 0 means that there is none }
  if Serial = 0 then Inc(Serial);
  Result := Serial;
end;

function THarfBuzzBuffer.AllocateLigId: Byte;
begin
  repeat
    { three bits only }
    Result := NextSerial and 7;
  until Result <> 0;
end;

function THarfBuzzBuffer.ReplaceGlyphs(CountIn, CountOut: LongInt; Glyphs: PLongWord): Boolean;
var Orig: THbGlyphInfo; I: LongInt;
begin
  if not MakeRoomFor(CountIn, CountOut) then Exit(False);
  Assert(Idx + CountIn <= Len);
  MergeClusters(Idx, Idx + CountIn);
  { the first of those that are replaced gives the rest }
  if Idx < Len then Orig := Info[Idx]
  else if OutLen > 0 then Orig := OutInfo[OutLen - 1]
  else Orig := OutInfo[0];
  for I := 0 to CountOut - 1 do
  begin
    OutInfo[OutLen + I] := Orig;
    OutInfo[OutLen + I].Codepoint := Glyphs[I];
  end;
  Inc(Idx, CountIn);
  Inc(OutLen, CountOut);
  Result := True;
end;

{ the usual case: one for one }
function THarfBuzzBuffer.ReplaceGlyph(Glyph: LongWord): Boolean;
begin
  Result := ReplaceGlyphs(1, 1, @Glyph);
end;

{ a glyph more, and nothing is read }
function THarfBuzzBuffer.OutputGlyph(Glyph: LongWord): Boolean;
begin
  Result := ReplaceGlyphs(0, 1, @Glyph);
end;

{ the same with all its properties }
function THarfBuzzBuffer.OutputInfo(const Item: THbGlyphInfo): Boolean;
var Copy: THbGlyphInfo;
begin
  { it may be in the memory that moves }
  Copy := Item;
  if not MakeRoomFor(0, 1) then Exit(False);
  OutInfo[OutLen] := Copy;
  Inc(OutLen);
  Result := True;
end;

function THarfBuzzBuffer.NextGlyph: Boolean;
begin
  if HaveOutput then
  begin
    { it isn't there already }
    if (OutInfo <> Info) or (OutLen <> Idx) then
    begin
      if not Ensure(OutLen + 1) then Exit(False);
      OutInfo[OutLen] := Info[Idx];
    end;
    { it is there already when nothing has changed so far }
    Inc(OutLen);
  end;
  Inc(Idx);
  Result := True;
end;

{ the same for several at once }
function THarfBuzzBuffer.NextGlyphs(N: LongInt): Boolean;
begin
  if HaveOutput then
  begin
    { they aren't there already }
    if (OutInfo <> Info) or (OutLen <> Idx) then
    begin
      if not Ensure(OutLen + N) then Exit(False);
      Move(Info[Idx], OutInfo[OutLen], N * kInfoSize);
    end;
    Inc(OutLen, N);
  end;
  Inc(Idx, N);
  Result := True;
end;

{ the glyph is gone, without a word about its cluster }
procedure THarfBuzzBuffer.SkipGlyph;
begin
  Inc(Idx);
end;

{ the flags of a glyph go with the cluster }
procedure SetCluster(var Item: THbGlyphInfo; Cluster: LongWord; Mask: LongWord = 0); inline;
begin
  { what was said of the old cluster is not true for the new one }
  if Item.Cluster <> Cluster then
    Item.Mask := Item.Mask and not LongWord(kHbGlyphFlagsDefined) or Mask and kHbGlyphFlagsDefined;
  Item.Cluster := Cluster;
end;

{ Its cluster must not be lost: it goes to the one before or after it }
procedure THarfBuzzBuffer.DeleteGlyph;
var Cluster, OldCluster, Mask: LongWord; I: LongInt;
begin
  Cluster := Info[Idx].Cluster;
  { others have it too }
  if ((Idx + 1 < Len) and (Cluster = Info[Idx + 1].Cluster)) or
    ((OutLen > 0) and (Cluster = OutInfo[OutLen - 1].Cluster)) then
  begin
    { others have it too }
  end
  else if OutLen > 0 then
  begin
    { the smaller number is kept, so all of the cluster before get it }
    if Cluster < OutInfo[OutLen - 1].Cluster then
    begin
      Mask := Info[Idx].Mask;
      OldCluster := OutInfo[OutLen - 1].Cluster;
      I := OutLen;
      while (I > 0) and (OutInfo[I - 1].Cluster = OldCluster) do
      begin
        SetCluster(OutInfo[I - 1], Cluster, Mask);
        Dec(I);
      end;
    end;
  end
  { nothing is before it, so it goes to the one after it }
  else if Idx + 1 < Len then
    MergeClusters(Idx, Idx + 2);
  SkipGlyph;
end;

{ when all is done, without an output of its own }
procedure THarfBuzzBuffer.DeleteGlyphsInPlace(Filter: THbFilterFunction);
var I, J, K, Count: LongInt; Cluster, OldCluster, Mask: LongWord;
begin
  J := 0;
  Count := Len;
  for I := 0 to Count - 1 do
  begin
    { it is to go }
    if Filter(Info[I]) then
    begin
      Cluster := Info[I].Cluster;
      { the next one has the same cluster, so nothing is lost }
      if (I + 1 < Count) and (Cluster = Info[I + 1].Cluster) then Continue;
      if J > 0 then
      begin
        { the smaller number is kept, so all of the cluster before get it }
        if Cluster < Info[J - 1].Cluster then
        begin
          Mask := Info[I].Mask;
          OldCluster := Info[J - 1].Cluster;
          K := J;
          while (K > 0) and (Info[K - 1].Cluster = OldCluster) do
          begin
            SetCluster(Info[K - 1], Cluster, Mask);
            Dec(K);
          end;
        end;
        { nothing is kept of it }
        Continue;
      end;
      { nothing is before it, so it goes to the one after it }
      if I + 1 < Count then MergeClusters(I, I + 2);
      Continue;
    end;
    { those that stay close up }
    if J <> I then
    begin
      Info[J] := Info[I];
      FPos[J] := FPos[I];
    end;
    Inc(J);
  end;
  Len := J;
end;

{ the masks for features }
procedure THarfBuzzBuffer.ResetMasks(Mask: LongWord);
var I: LongInt;
begin
  for I := 0 to Len - 1 do Info[I].Mask := Mask;
end;

procedure THarfBuzzBuffer.AddMasks(Mask: LongWord);
var I: LongInt;
begin
  for I := 0 to Len - 1 do Info[I].Mask := Info[I].Mask or Mask;
end;

{ for a feature that is only on in a part of the text }
procedure THarfBuzzBuffer.SetMasks(Value, Mask, ClusterStart, ClusterEnd: LongWord);
var I: LongInt;
begin
  if Mask = 0 then Exit;
  Value := Value and Mask;
  { as many as there are, so it counts as work }
  Dec(MaxOps, Len);
  if MaxOps < 0 then Successful := False;
  for I := 0 to Len - 1 do
    if (ClusterStart <= Info[I].Cluster) and ((Info[I].Cluster < ClusterEnd) or (ClusterEnd = $FFFFFFFF)) then
      { the last one means up to the end }
      Info[I].Mask := Info[I].Mask and not Mask or Value;
end;

procedure THarfBuzzBuffer.ReverseRange(Start, End_: LongInt);
var I, J: LongInt; T: THbGlyphInfo; P: THbGlyphPosition;
begin
  if End_ - Start < 2 then Exit;
  I := Start;
  J := End_ - 1;
  while I < J do
  begin
    { the first and the last change places, and so on to the middle }
    T := Info[I];
    Info[I] := Info[J];
    Info[J] := T;
    { the positions go with the glyphs }
    if HavePositions then
    begin
      P := FPos[I];
      FPos[I] := FPos[J];
      FPos[J] := P;
    end;
    Inc(I);
    Dec(J);
  end;
end;

{ all of it }
procedure THarfBuzzBuffer.Reverse;
begin
  ReverseRange(0, Len);
end;

{ the groups change places, and stay as they are inside }
procedure THarfBuzzBuffer.ReverseGroups(Group: THbGroupFunction; MergeClusters_: Boolean);
var Start, End_: LongInt;
begin
  Start := 0;
  while Start < Len do
  begin
    End_ := GroupEnd(Start, Group);
    if MergeClusters_ then MergeClusters(Start, End_);
    { turned round twice, each group is as it was }
    ReverseRange(Start, End_);
    Start := End_;
  end;
  Reverse;
end;

{ clusters can be read from right to left then }
procedure THarfBuzzBuffer.ReverseClusters;
begin
  ReverseGroups(ClusterGroup);
end;

{ goes on as long as the next one belongs to it }
function THarfBuzzBuffer.GroupEnd(Start: LongInt; Group: THbGroupFunction): LongInt;
begin
  Result := Start + 1;
  while (Result < Len) and Group(Info[Result - 1], Info[Result]) do Inc(Result);
end;

function THarfBuzzBuffer.GraphemeEnd(Start: LongInt): LongInt;
begin
  Result := GroupEnd(Start, HbGraphemeGroup);
end;

function THarfBuzzBuffer.ClusterEnd(Start: LongInt): LongInt;
begin
  Result := GroupEnd(Start, ClusterGroup);
end;

function THarfBuzzBuffer.SyllableEnd(Start: LongInt): LongInt;
begin
  Result := GroupEnd(Start, SyllableGroup);
end;

procedure THarfBuzzBuffer.Sort(Start, End_: LongInt; Compare: THbCompareFunction);
var I, J: LongInt; T: THbGlyphInfo;
begin
  Assert(not HavePositions);
  { those with the same value stay in their order }
  for I := Start + 1 to End_ - 1 do
  begin
    J := I;
    { those that are alike stay in their order }
    while (J > Start) and (Compare(Info[J - 1], Info[I]) > 0) do Dec(J);
    if I = J then Continue;
    { nobody can tell any more which character is where }
    MergeClusters(J, I + 1);
    T := Info[I];
    Move(Info[J], Info[J + 1], (I - J) * kInfoSize);
    Info[J] := T;
  end;
end;

procedure THarfBuzzBuffer.MergeClusters(Start, End_: LongInt);
begin
  if End_ - Start < 2 then Exit;
  { in the other levels clusters stay, and it is only noted }
  if ClusterLevel in [kHbMonotoneGraphemes, kHbMonotoneCharacters] then MergeClustersImpl(Start, End_)
  else UnsafeToBreak(Start, End_);
end;

{ the same, but also at the level that knows only graphemes }
procedure THarfBuzzBuffer.MergeGraphemeClusters(Start, End_: LongInt);
begin
  if End_ - Start < 2 then Exit;
  if ClusterLevel in [kHbMonotoneGraphemes, kHbGraphemes] then MergeClustersImpl(Start, End_)
  else UnsafeToBreak(Start, End_);
end;

{ for what is written already }
procedure THarfBuzzBuffer.MergeOutClusters(Start, End_: LongInt);
begin
  if End_ - Start < 2 then Exit;
  if ClusterLevel in [kHbMonotoneGraphemes, kHbMonotoneCharacters] then MergeOutClustersImpl(Start, End_);
end;

procedure THarfBuzzBuffer.MergeOutGraphemeClusters(Start, End_: LongInt);
begin
  if End_ - Start < 2 then Exit;
  if ClusterLevel in [kHbMonotoneGraphemes, kHbGraphemes] then MergeOutClustersImpl(Start, End_);
end;

{ all get the smallest number of them }
procedure THarfBuzzBuffer.MergeClustersImpl(Start, End_: LongInt);
var Cluster, Old: LongWord; I: LongInt;
begin
  Dec(MaxOps, End_ - Start);
  if MaxOps < 0 then Successful := False;
  { the smallest number of all of them }
  Cluster := Info[Start].Cluster;
  for I := Start + 1 to End_ - 1 do
    if Info[I].Cluster < Cluster then Cluster := Info[I].Cluster;
  { the clusters at both ends as a whole }
  if Cluster <> Info[End_ - 1].Cluster then
    while (End_ < Len) and (Info[End_ - 1].Cluster = Info[End_].Cluster) do Inc(End_);
  if Cluster <> Info[Start].Cluster then
    while (Idx < Start) and (Info[Start - 1].Cluster = Info[Start].Cluster) do Dec(Start);
  { a part of the first cluster has been written already }
  if (Idx = Start) and (Info[Start].Cluster <> Cluster) then
  begin
    Old := Info[Start].Cluster;
    I := OutLen;
    while (I > 0) and (OutInfo[I - 1].Cluster = Old) do
    begin
      SetCluster(OutInfo[I - 1], Cluster);
      Dec(I);
    end;
  end;
  { and now the part itself }
  for I := Start to End_ - 1 do SetCluster(Info[I], Cluster);
end;

procedure THarfBuzzBuffer.MergeOutClustersImpl(Start, End_: LongInt);
var Cluster, Old: LongWord; I: LongInt;
begin
  Dec(MaxOps, End_ - Start);
  if MaxOps < 0 then Successful := False;
  { the same on the side of the output }
  Cluster := OutInfo[Start].Cluster;
  for I := Start + 1 to End_ - 1 do
    if OutInfo[I].Cluster < Cluster then Cluster := OutInfo[I].Cluster;
  { whole clusters at both ends }
  while (Start > 0) and (OutInfo[Start - 1].Cluster = OutInfo[Start].Cluster) do Dec(Start);
  while (End_ < OutLen) and (OutInfo[End_ - 1].Cluster = OutInfo[End_].Cluster) do Inc(End_);
  { a part of the last cluster has not been read yet }
  if End_ = OutLen then
  begin
    Old := OutInfo[End_ - 1].Cluster;
    I := Idx;
    while (I < Len) and (Info[I].Cluster = Old) do
    begin
      SetCluster(Info[I], Cluster);
      Inc(I);
    end;
  end;
  { the part itself }
  for I := Start to End_ - 1 do SetCluster(OutInfo[I], Cluster);
end;

{ Flags go to all that is not in Cluster }
procedure THarfBuzzBuffer.SetInfoFlags(Infos: PHbGlyphInfo; Start, End_: LongInt; Cluster, Flags: LongWord);
var First, Last: LongWord; I: LongInt;
begin
  if Start = End_ then Exit;
  { as many as there are, so it counts as work }
  Dec(MaxOps, End_ - Start);
  if MaxOps < 0 then Successful := False;
  First := Infos[Start].Cluster;
  Last := Infos[End_ - 1].Cluster;
  { the cluster may lie anywhere in between, so each is looked at }
  if (ClusterLevel = kHbCharacters) or ((Cluster <> First) and (Cluster <> Last)) then
  begin
    for I := Start to End_ - 1 do
      if Cluster <> Infos[I].Cluster then Infos[I].Mask := Infos[I].Mask or Flags;
    Exit;
  end;
  { the numbers only go one way, so the cluster is at one end }
  if Cluster = First then
  begin
    I := End_;
    while (Start < I) and (Infos[I - 1].Cluster <> First) do
    begin
      { all but the cluster with the smallest number get the flags }
      Infos[I - 1].Mask := Infos[I - 1].Mask or Flags;
      Dec(I);
    end;
  end
  else begin
    I := Start;
    while (I < End_) and (Infos[I].Cluster <> Last) do
    begin
      Infos[I].Mask := Infos[I].Mask or Flags;
      Inc(I);
    end;
  end;
end;

{ the smallest number among them }
function THarfBuzzBuffer.FindMinCluster(Infos: PHbGlyphInfo; Start, End_: LongInt; Cluster: LongWord): LongWord;
var I: LongInt;
begin
  Result := Cluster;
  { there are none }
  if Start = End_ then Exit;
  if ClusterLevel = kHbCharacters then
  begin
    for I := Start to End_ - 1 do
      if Infos[I].Cluster < Result then Result := Infos[I].Cluster;
    Exit;
  end;
  if Infos[Start].Cluster < Result then Result := Infos[Start].Cluster;
  if Infos[End_ - 1].Cluster < Result then Result := Infos[End_ - 1].Cluster;
end;

{ Start is in OutInfo if FromOutBuffer, and End_ in Info. Interior: not to the
  first cluster, as one can break before it }
procedure THarfBuzzBuffer.SetGlyphFlags(Flags: LongWord; Start, End_: LongInt; Interior, FromOutBuffer: Boolean);
var I: LongInt; Cluster: LongWord;
begin
  { so far apart that marking all of them would take too long }
  if (End_ <> MaxInt) and (LongWord(End_ - Start) > 255) then Exit;
  if End_ > Len then End_ := Len;
  { there is no place inside of one glyph }
  if Interior and not FromOutBuffer and (End_ - Start < 2) then Exit;
  if not FromOutBuffer or not HaveOutput then
  begin
    if not Interior then
      for I := Start to End_ - 1 do Info[I].Mask := Info[I].Mask or Flags
    else begin
      Cluster := FindMinCluster(Info, Start, End_, $FFFFFFFF);
      SetInfoFlags(Info, Start, End_, Cluster, Flags);
    end;
    Exit;
  end;
  { a part is where they are written, and the rest where they are read }
  Assert(Start <= OutLen);
  Assert(Idx <= End_);
  { every glyph gets them, whatever its cluster }
  if not Interior then
  begin
    for I := Start to OutLen - 1 do OutInfo[I].Mask := OutInfo[I].Mask or Flags;
    for I := Idx to End_ - 1 do Info[I].Mask := Info[I].Mask or Flags;
  end
  else begin
    Cluster := FindMinCluster(Info, Idx, End_, $FFFFFFFF);
    Cluster := FindMinCluster(OutInfo, Start, OutLen, Cluster);
    SetInfoFlags(OutInfo, Start, OutLen, Cluster, Flags);
    SetInfoFlags(Info, Idx, End_, Cluster, Flags);
  end;
end;

{ what a cluster is made of depends on its neighbours }
procedure THarfBuzzBuffer.UnsafeToBreak(Start, End_: LongInt);
begin
  SetGlyphFlags(kHbUnsafeToBreak or kHbUnsafeToConcat, Start, End_, True, False);
end;

procedure THarfBuzzBuffer.SafeToInsertTatweel(Start, End_: LongInt);
begin
  { if nobody asks for it, it is at least known that no line can end here }
  if kHbProduceSafeToInsertTatweel in Flags then SetGlyphFlags(kHbSafeToInsertTatweel, Start, End_, True, False)
  else UnsafeToBreak(Start, End_);
end;

{ the text could be shaped in parts, but not joined here }
procedure THarfBuzzBuffer.UnsafeToConcat(Start, End_: LongInt);
begin
  if kHbProduceUnsafeToConcat in Flags then SetGlyphFlags(kHbUnsafeToConcat, Start, End_, False, False);
end;

procedure THarfBuzzBuffer.UnsafeToBreakFromOutBuffer(Start, End_: LongInt);
begin
  SetGlyphFlags(kHbUnsafeToBreak or kHbUnsafeToConcat, Start, End_, True, True);
end;

procedure THarfBuzzBuffer.UnsafeToConcatFromOutBuffer(Start, End_: LongInt);
begin
  if kHbProduceUnsafeToConcat in Flags then SetGlyphFlags(kHbUnsafeToConcat, Start, End_, False, True);
end;

{ only the flags that callers can see }
procedure THarfBuzzBuffer.ClearGlyphFlags(Mask: LongWord);
var I: LongInt;
begin
  for I := 0 to Len - 1 do
    Info[I].Mask := Info[I].Mask and not LongWord(kHbGlyphFlagsDefined) or Mask and kHbGlyphFlagsDefined;
end;

{ looks up once what is asked often later }
procedure THarfBuzzBuffer.SetUnicodeProps(var Item: THbGlyphInfo);
var C: LongWord; Category: TCharCategory; Props: Word;
begin
  C := Item.Codepoint;
  Category := u_charType(C);
  Props := Ord(Category);
  { there is nothing invisible in ASCII but controls, and no marks }
  if C >= $80 then
  begin
    if harfbuzz.unicode.IsDefaultIgnorable(C) then
    begin
      Include(Scratch, kHbHasDefaultIgnorables);
      Props := Props or kHbIgnorable;
      case C of
        $200C: Props := Props or kHbZwnj;
        $200D: Props := Props or kHbZwj;
        { Mongolian variation selectors, and tags: not to be seen, but lookups
          have to see them }
        $180B..$180D, $180F, $E0020..$E007F: Props := Props or kHbHidden;
        $034F:
        begin
          Include(Scratch, kHbHasCgj);
          Props := Props or kHbHidden;
        end;
      end;
    end;
    if IsMarkCategory(Category) then
    begin
      Include(Scratch, kHbHasContinuations);
      { the class is in the upper byte }
      Props := Props or kHbContinuation or ModifiedCombiningClass(C) shl 8;
    end;
  end;
  Item.UnicodeProps := Props;
end;

{ this one goes on too, though it is no mark }
procedure THarfBuzzBuffer.SetContinuation(var Item: THbGlyphInfo);
begin
  Include(Scratch, kHbHasContinuations);
  Item.UnicodeProps := Item.UnicodeProps or kHbContinuation;
end;

{ one look then says if a lookup can find anything }
procedure THarfBuzzBuffer.UpdateDigest;
var I: LongInt;
begin
  Digest.Clear;
  for I := 0 to Len - 1 do Digest.Add(Info[I].Codepoint);
end;

end.
