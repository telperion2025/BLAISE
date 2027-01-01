{ blink.shape_result - text as glyphs with their places, and parts of it. After
  Chromium 150's third_party/blink/renderer/platform/fonts/shaping/
  shape_result.cc, shape_result_run.h, shape_result_view.cc,
  glyph_data_range.cc, glyph_bounds_accumulator.h, glyph_data.h and
  ../canvas_rotation_in_vertical.h. Copyright (c) 2012-2013 Google Inc.,
  2013 BlackBerry Limited, 2017-2025 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - TShapeResult and TShapeResultView have a common ancestor. What the original
    has twice, or as a template for both, is there once: the glyphs one after
    the other, and what they cover.
  - Widths count 65536ths of a pixel; see blink.shape_result_spacing.
  - The bounds of glyphs are put together one by one, not four at a time.
  - Stretched signs for MathML will come with it. IndividualCharacterRanges and
    ByteSize are missing. }
unit blink.shape_result;

{$mode delphi}{$H+}{$implicitexceptions off}
{$modeswitch nestedprocvars}{$pointermath on}{$Q-}{$R-}{$excessprecision off}

interface

uses base.strings.string_view, gfx.geometry, blink.heap, blink.layout_unit, blink.text_direction,
  blink.justification_opportunity, blink.font_description, blink.simple_font_data, blink.font,
  blink.shape_result_spacing, harfbuzz.unicode, harfbuzz.buffer;

const
  kMaxGlyphCharacterIndex = $7FFF;
  { of one run }
  kMaxRunGlyphs = $8000;
  { behind the last character of any text }
  kEndOfShapeResult = MaxInt;

type
  { how the canvas is turned back for letters that stand upright in vertical text, and whether they must be slanted }
  TCanvasRotationInVertical = (kRegularRotation, kRotateCanvasUpright, kObliqueRotation, kRotateCanvasUprightOblique);

  TAdjustMidCluster = (kAdjustToEnd, kAdjustToStart);

  THarfBuzzRunGlyphData = packed record
  private
    { the highest bit says that it is not safe to break }
    FIndex: Word;
    function GetCharacterIndex: LongInt; inline;
    procedure SetCharacterIndex(Value: LongInt); inline;
    function GetSafe: Boolean; inline;
    procedure SetSafe(Value: Boolean); inline;
  public
    Glyph: TGlyph;
    Advance: TTextRunLayoutUnit;
    class function Create(AGlyph: TGlyph; ACharacterIndex: LongInt; SafeToBreakBefore: Boolean;
      AnAdvance: TTextRunLayoutUnit): THarfBuzzRunGlyphData; static; inline;
    procedure AddAdvance(Value: TTextRunLayoutUnit); inline;
    { where the first character of its cluster is, counted from the beginning of the run }
    property CharacterIndex: LongInt read GetCharacterIndex write SetCharacterIndex;
    { the glyphs on both sides would be the same if the text began here }
    property IsSafeToBreakBefore: Boolean read GetSafe write SetSafe;
  end;
  PHarfBuzzRunGlyphData = ^THarfBuzzRunGlyphData;

  TGlyphOffset = TVector2dF;

  { neighbours that count upwards, or downwards }
  TGlyphDataRange = record
    Start, Size: LongInt;
  end;

  { glyphs from one font, in the order from left to right, or from top to bottom }
  TShapeResultRun = class(TGarbageCollected)
  private
    FFontData: TSimpleFontData;
    FGraphemes: TArray<LongInt>;
    FStartIndex, FNumCharacters: LongInt;
    FWidth: Single;
    FScript: THbScript;
    FDirection: THbDirection;
    FRotation: TCanvasRotationInVertical;
    procedure CopyGlyphs(Source: TShapeResultRun; const Range: TGlyphDataRange; At: LongInt);
    function MergeIfPossible(Other: TShapeResultRun): TShapeResultRun;
    procedure LimitNumGlyphs(StartGlyph: LongInt; var NumGlyphs_: LongInt; out NumGlyphsRemoved: LongInt;
      Infos: PHbGlyphInfo);
    { the first glyph at the character Index or after it, in the order of the text }
    function LowerBound(const Range: TGlyphDataRange; Index: LongInt): LongInt;
    procedure CharacterIndexForXPosition(TargetX: Single; BreakGlyphs: Boolean; out Left, Right: LongInt;
      out OriginX, Advance: Single);
  public
    Glyphs: array of THarfBuzzRunGlyphData;
    { empty if all are where they would be anyhow }
    Offsets: array of TGlyphOffset;
    constructor Create(AFontData: TSimpleFontData; ADirection: THbDirection; ARotation: TCanvasRotationInVertical;
      AScript: THbScript; AStartIndex, ANumGlyphs, ANumCharacters: LongInt);
    constructor CreateCopy(Source: TShapeResultRun);
    procedure Trace(Visitor: TVisitor); override;
    function NumGlyphs: LongInt; inline;
    function IsLtr: Boolean; inline;
    function IsRtl: Boolean; inline;
    function IsHorizontal: Boolean; inline;
    function HasLigatures: Boolean;
    procedure SetOffsetAt(I: LongInt; const Offset: TGlyphOffset);
    procedure AddOffsetWidthAt(I: LongInt; Delta: Single);
    procedure AddOffsetHeightAt(I: LongInt; Delta: Single);
    procedure CopyFromRange(Source: TShapeResultRun; const Range: TGlyphDataRange);
    procedure ReverseGlyphs;
    procedure Shrink(NewSize: LongInt);
    function AllGlyphs: TGlyphDataRange;
    { those of the characters from Start to End_ }
    function FindGlyphDataRange(const Range: TGlyphDataRange; StartCharacter, EndCharacter: LongInt): TGlyphDataRange;
    { nil if it has no glyphs }
    function CreateSubRun(Start, End_: LongInt): TShapeResultRun;
    function NextSafeToBreakOffset(Offset: LongInt): LongInt;
    function PreviousSafeToBreakOffset(Offset: LongInt): LongInt;
    function XPositionForVisualOffset(Offset: LongInt; Adjust: TAdjustMidCluster): Single;
    function XPositionForOffset(Offset: LongInt; Adjust: TAdjustMidCluster): Single;
    function NumGraphemes(Start, End_: LongInt): LongInt;
    property FontData: TSimpleFontData read FFontData;
    property StartIndex: LongInt read FStartIndex;
    property NumCharacters: LongInt read FNumCharacters;
    property Width: Single read FWidth;
    property Script: THbScript read FScript;
    property Direction: THbDirection read FDirection;
    property CanvasRotation: TCanvasRotationInVertical read FRotation;
  end;

  { a run, or part of one }
  TShapeResultPart = record
    Run: TShapeResultRun;
    Range: TGlyphDataRange;
    StartIndex: LongInt;
    { how many characters of the run are before it }
    Offset: LongInt;
    NumCharacters: LongInt;
    Width: Single;
    function PreviousSafeToBreakOffset(AnOffset: LongInt): LongInt;
  end;
  PShapeResultPart = ^TShapeResultPart;

  { CharacterIndex is that of the text }
  TGlyphCallback = procedure(CharacterIndex: LongInt; Glyph: TGlyph; const Offset: TGlyphOffset; TotalAdvance: Single;
    IsHorizontal: Boolean; Rotation: TCanvasRotationInVertical; FontData: TSimpleFontData) is nested;
  TGraphemeClusterCallback = procedure(CharacterIndex: LongInt; TotalAdvance: Single; Graphemes: LongInt;
    ClusterAdvance: Single; Rotation: TCanvasRotationInVertical) is nested;

  TRunFontData = record
    FontData: TSimpleFontData;
    GlyphCount: LongInt;
  end;

  TShapeResultBase = class(TGarbageCollected)
  protected
    { what is added to the StartIndex of a part }
    FIndexOffset: LongInt;
    FStartIndex, FNumCharacters: LongInt;
    FWidth: Single;
    FDirection: TTextDirection;
    FHasVerticalOffsets: Boolean;
    function GetStartIndex: LongInt; virtual; abstract;
    procedure ComputePartInkBounds(const Part: TShapeResultPart; RunAdvance: Single; var InkBounds: TRectF);
  public
    function PartCount: LongInt; virtual; abstract;
    procedure GetPart(I: LongInt; out Part: TShapeResultPart); virtual; abstract;
    function EndIndex: LongInt; inline;
    { up to the next 64th of a pixel }
    function SnappedWidth: TLayoutUnit; inline;
    function IsLtr: Boolean; inline;
    function IsRtl: Boolean; inline;
    function NumGlyphs: LongInt;
    { these return where the next one would be }
    function ForEachGlyph(InitialAdvance: Single; Callback: TGlyphCallback): Single; overload;
    function ForEachGlyph(InitialAdvance: Single; From, To_: LongInt; Callback: TGlyphCallback): Single; overload;
    { Text begins IndexOffset characters before this }
    function ForEachGraphemeClusters(const Text: TStringView16; InitialAdvance: Single; From, To_, IndexOffset: LongInt;
      Callback: TGraphemeClusterCallback): Single;
    { what the glyphs cover, from the beginning of the baseline }
    function ComputeInkBounds: TRectF; virtual;
    { each once }
    function UsedFonts: TArray<TSimpleFontData>;
    function GetRunFontData: TArray<TRunFontData>;
    { the first and the last character behind it, counted from the beginning of the text that was shaped }
    property StartIndex: LongInt read GetStartIndex;
    property NumCharacters: LongInt read FNumCharacters;
    property Width: Single read FWidth;
    property Direction: TTextDirection read FDirection;
    property HasVerticalOffsets: Boolean read FHasVerticalOffsets;
  end;

  TOffsetWithSpacing = record
    { before the character at Offset }
    Offset: LongInt;
    Spacing: Single;
  end;

  TShapeResult = class;

  TShapeRange = record
    Start, End_: LongInt;
    Target: TShapeResult;
  end;

  TShapeResultCharacterData = record
    XPosition: TLayoutUnit;
    IsClusterBase, SafeToBreakBefore, HasAutoSpacingAfter: Boolean;
  end;

  TShapeResult = class(TShapeResultBase)
  private
    { in the order in which they are seen }
    FRuns: TArray<TShapeResultRun>;
    FCharacterPosition: TArray<TShapeResultCharacterData>;
    FIsAppliedSpacing: Boolean;
    procedure InsertRunSorted(Run: TShapeResultRun);
    procedure ComputeGlyphPositions(Run: TShapeResultRun; StartGlyph, NumGlyphs_: LongInt; Buffer: THarfBuzzBuffer);
    procedure ReorderRtlRuns(SizeBefore: LongInt);
    procedure EnsureGraphemes(const Text: TStringView16);
    procedure OffsetForPositionInternal(TargetX: Single; BreakGlyphs: Boolean; out Left, Right: LongInt;
      out OriginX, Advance: Single);
    function CopyRangeInternal(RunIndex, StartOffset, EndOffset: LongInt; Target: TShapeResult): LongInt;
    procedure ComputePositionData;
    function ApplySpacingOrExpansion(var Spacing: TShapeResultSpacing; IsExpansion: Boolean; Method: TTextJustify;
      TextStartOffset: LongInt): TTextRunLayoutUnit;
    function GetRun(I: LongInt): TShapeResultRun; inline;
  protected
    function GetStartIndex: LongInt; override;
  public
    constructor Create(AStartIndex, ANumCharacters: LongInt; ADirection: TTextDirection);
    constructor CreateCopy(Source: TShapeResult);
    class function CreateForTabulationCharacters(Font: TFont; ADirection: TTextDirection; const TabSize: TTabSize;
      Position: Single; AStartIndex, Length_: LongInt): TShapeResult; static;
    class function CreateForSpaces(Font: TFont; ADirection: TTextDirection; AStartIndex, Length_: LongInt;
      AWidth: Single): TShapeResult; static;
    procedure Trace(Visitor: TVisitor); override;
    function PartCount: LongInt; override;
    procedure GetPart(I: LongInt; out Part: TShapeResultPart); override;

    { for the shaper: takes glyphs out of Buffer. NextStartGlyph is less than all if they don't fit in one run }
    procedure InsertRun(Run: TShapeResultRun; StartGlyph, NumGlyphs_: LongInt; out NextStartGlyph: LongInt;
      Buffer: THarfBuzzBuffer);
    function InsertRunForTesting(AStartIndex, ANumCharacters: LongInt; ADirection: TTextDirection;
      const SafeBreakOffsets: array of LongInt): TShapeResultRun;

    function HasLigatures: Boolean;
    function HasFallbackFonts(PrimaryFont: TSimpleFontData): Boolean;
    function IsStartSafeToBreak: Boolean;
    { the next one from Index on, and the last one up to it }
    function NextSafeToBreakOffset(Index: LongInt): LongInt;
    function PreviousSafeToBreakOffset(Index: LongInt): LongInt;
    procedure AddUnsafeToBreak(const AnOffsets: array of LongInt);

    { which character is at X }
    function OffsetForPosition(X: Single): LongInt;
    { between which characters a click there puts the caret }
    function CaretOffsetForHitTest(X: Single; const Text: TStringView16): LongInt;
    function OffsetToFit(X: Single; LineDirection: TTextDirection): LongInt;
    function PositionForOffset(Offset: LongInt; Adjust: TAdjustMidCluster = kAdjustToEnd): Single;
    function CaretPositionForOffset(Offset: LongInt; const Text: TStringView16;
      Adjust: TAdjustMidCluster = kAdjustToEnd): Single;

    { the same with a table, which this makes. It counts from the StartIndex }
    procedure EnsurePositionData;
    function CachedOffsetForPosition(const X: TLayoutUnit): LongInt;
    function CachedPositionForOffset(Offset: LongInt): TLayoutUnit;
    { but these from the beginning of the text }
    function CachedWidth(StartOffset, EndOffset: LongInt): TLayoutUnit;
    function CachedNextSafeToBreakOffset(Offset: LongInt): LongInt;
    function CachedPreviousSafeToBreakOffset(Offset: LongInt): LongInt;

    procedure ApplySpacing(var Spacing: TShapeResultSpacing; TextStartOffset: LongInt = 0);
    { returns what was added after the last }
    function ApplyExpansion(Method: TTextJustify; var Spacing: TShapeResultSpacing;
      TextStartOffset: LongInt): TTextRunLayoutUnit;
    procedure ApplyLeadingExpansion(const Expansion: TLayoutUnit);
    procedure ApplyTrailingExpansion(const Expansion: TLayoutUnit);
    { AnOffsets must be in order }
    procedure ApplyTextAutoSpacing(const AnOffsets: array of TOffsetWithSpacing);
    function HasAutoSpacingAfter(Offset: LongInt): Boolean;
    function HasAutoSpacingBefore(Offset: LongInt): Boolean;
    { a copy of this range, without what is added after its last letter }
    function UnapplyAutoSpacing(SpacingWidth: Single; StartOffset, BreakOffset: LongInt): TShapeResult;
    { one more, if it fits without that }
    function AdjustOffsetForAutoSpacing(SpacingWidth: Single; Offset: LongInt; Position: Single): LongInt;

    { puts a part of this behind what is in Target }
    procedure CopyRange(StartOffset, EndOffset: LongInt; Target: TShapeResult);
    { they must be in order }
    procedure CopyRanges(const Ranges: array of TShapeRange);
    function SubRange(StartOffset, EndOffset: LongInt): TShapeResult;
    { the same, elsewhere in the text }
    function CopyAdjustedOffset(NewStartIndex: LongInt): TShapeResult;
    { False: it has no glyph }
    function EmphasisMarkGlyphData(const Description: TFontDescription; out Glyph: TGlyph;
      out FontData: TSimpleFontData; out Rotation: TCanvasRotationInVertical): Boolean;

    property Runs[I: LongInt]: TShapeResultRun read GetRun;
    property IsAppliedSpacing: Boolean read FIsAppliedSpacing;
    { only after EnsurePositionData }
    property CharacterPosition: TArray<TShapeResultCharacterData> read FCharacterPosition;
  end;

  TShapeResultSegment = record
    { a TShapeResult, or another view }
    Source: TShapeResultBase;
    StartIndex, EndIndex: LongInt;
    class function Create(ASource: TShapeResultBase; AStart: LongInt = 0;
      AnEnd: LongInt = kEndOfShapeResult): TShapeResultSegment; static; inline;
  end;

  { parts of one or several results in a row, for example a line. It shares the glyphs with them }
  TShapeResultView = class(TShapeResultBase)
  private
    FParts: TArray<TShapeResultPart>;
    { What ComputeInkBounds has found. A view never changes, and painting asks for it each time to know whether the text
      is near the window. }
    FInkBounds: TRectF;
    FHasInkBounds: Boolean;
    procedure Populate(const Segment: TShapeResultSegment);
  protected
    function GetStartIndex: LongInt; override;
  public
    constructor Create(const Segments: array of TShapeResultSegment); overload;
    { all of it, or the characters from AStart to AnEnd }
    constructor Create(Source: TShapeResultBase); overload;
    constructor Create(Source: TShapeResultBase; AStart, AnEnd: LongInt); overload;
    procedure Trace(Visitor: TVisitor); override;
    function PartCount: LongInt; override;
    procedure GetPart(I: LongInt; out Part: TShapeResultPart); override;
    function ComputeInkBounds: TRectF; override;
    function CreateShapeResult: TShapeResult;
    function PreviousSafeToBreakOffset(Index: LongInt): LongInt;
  end;

function IsCanvasRotationInVerticalUpright(Rotation: TCanvasRotationInVertical): Boolean; inline;
function IsCanvasRotationOblique(Rotation: TCanvasRotationInVertical): Boolean; inline;

implementation

uses Math, blink.string_functions, blink.font_metrics, blink.character_break_iterator;

const
  { one bit of the index is used for this, as there are very many glyphs }
  kUnsafeToBreak = $8000;

function IsCanvasRotationInVerticalUpright(Rotation: TCanvasRotationInVertical): Boolean;
begin
  Result := Rotation in [kRotateCanvasUpright, kRotateCanvasUprightOblique];
end;

function IsCanvasRotationOblique(Rotation: TCanvasRotationInVertical): Boolean;
begin
  Result := Rotation in [kObliqueRotation, kRotateCanvasUprightOblique];
end;

{ ------------------------------------------- THarfBuzzRunGlyphData --- }

{ a glyph with its place in the text and its width in one small record }
class function THarfBuzzRunGlyphData.Create(AGlyph: TGlyph; ACharacterIndex: LongInt; SafeToBreakBefore: Boolean;
  AnAdvance: TTextRunLayoutUnit): THarfBuzzRunGlyphData;
begin
  Result.Glyph := AGlyph;
  Result.FIndex := ACharacterIndex and kMaxGlyphCharacterIndex;
  if not SafeToBreakBefore then
    Result.FIndex := Result.FIndex or kUnsafeToBreak;
  Result.Advance := AnAdvance;
end;

{ without the highest bit }
function THarfBuzzRunGlyphData.GetCharacterIndex: LongInt;
begin
  Result := FIndex and kMaxGlyphCharacterIndex;
end;

{ the bit stays as it was }
procedure THarfBuzzRunGlyphData.SetCharacterIndex(Value: LongInt);
begin
  FIndex := FIndex and kUnsafeToBreak or Value and kMaxGlyphCharacterIndex;
end;

function THarfBuzzRunGlyphData.GetSafe: Boolean;
begin
  Result := FIndex and kUnsafeToBreak = 0;
end;

procedure THarfBuzzRunGlyphData.SetSafe(Value: Boolean);
begin
  if Value then
    FIndex := FIndex and kMaxGlyphCharacterIndex
  else
    FIndex := FIndex or kUnsafeToBreak;
end;

procedure THarfBuzzRunGlyphData.AddAdvance(Value: TTextRunLayoutUnit);
begin
  Advance := TextRunUnitAdd(Advance, Value);
end;

{ ------------------------------------------------- TShapeResultRun --- }

{ the glyphs are filled in later }
constructor TShapeResultRun.Create(AFontData: TSimpleFontData; ADirection: THbDirection;
  ARotation: TCanvasRotationInVertical; AScript: THbScript; AStartIndex, ANumGlyphs, ANumCharacters: LongInt);
begin
  inherited Create;
  SetLength(Glyphs, Min(ANumGlyphs, kMaxRunGlyphs));
  FFontData := AFontData;
  FDirection := ADirection;
  FRotation := ARotation;
  FScript := AScript;
  FStartIndex := AStartIndex;
  FNumCharacters := ANumCharacters;
end;

{ the numbers of the letters never change, so both can have the same list }
constructor TShapeResultRun.CreateCopy(Source: TShapeResultRun);
begin
  Create(Source.FFontData, Source.FDirection, Source.FRotation, Source.FScript, Source.FStartIndex, 0,
    Source.FNumCharacters);
  Glyphs := Copy(Source.Glyphs);
  Offsets := Copy(Source.Offsets);
  FGraphemes := Source.FGraphemes;
  FWidth := Source.FWidth;
end;

procedure TShapeResultRun.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FFontData);
  inherited;
end;

{ from left to right, or from top to bottom }
function TShapeResultRun.NumGlyphs: LongInt;
begin
  Result := Length(Glyphs);
end;

function TShapeResultRun.IsLtr: Boolean;
begin
  Result := FDirection in [kHbLtr, kHbTtb];
end;

function TShapeResultRun.IsRtl: Boolean;
begin
  Result := FDirection in [kHbRtl, kHbBtt];
end;

function TShapeResultRun.IsHorizontal: Boolean;
begin
  Result := FDirection in [kHbLtr, kHbRtl];
end;

{ fewer glyphs than characters: some of them were joined }
function TShapeResultRun.HasLigatures: Boolean;
begin
  Result := NumGlyphs < FNumCharacters;
end;

{ most text needs no offsets, so the list is only made for the first that is not
  zero }
procedure TShapeResultRun.SetOffsetAt(I: LongInt; const Offset: TGlyphOffset);
begin
  if Offsets = nil then
  begin
    if Offset.IsZero then
      Exit;
    SetLength(Offsets, NumGlyphs);
  end;
  Offsets[I] := Offset;
end;

procedure TShapeResultRun.AddOffsetWidthAt(I: LongInt; Delta: Single);
begin
  if Offsets = nil then
    SetLength(Offsets, NumGlyphs);
  Offsets[I].X := Offsets[I].X + Delta;
end;

procedure TShapeResultRun.AddOffsetHeightAt(I: LongInt; Delta: Single);
begin
  if Offsets = nil then
    SetLength(Offsets, NumGlyphs);
  Offsets[I].Y := Offsets[I].Y + Delta;
end;

{ part of another run, to the place At of this one }
procedure TShapeResultRun.CopyGlyphs(Source: TShapeResultRun; const Range: TGlyphDataRange; At: LongInt);
begin
  if Range.Size = 0 then
    Exit;
  Move(Source.Glyphs[Range.Start], Glyphs[At], Range.Size * SizeOf(THarfBuzzRunGlyphData));
  { without offsets there, those here stay zero }
  if Source.Offsets = nil then
    Exit;
  if Offsets = nil then
    SetLength(Offsets, NumGlyphs);
  Move(Source.Offsets[Range.Start], Offsets[At], Range.Size * SizeOf(TGlyphOffset));
end;

procedure TShapeResultRun.CopyFromRange(Source: TShapeResultRun; const Range: TGlyphDataRange);
begin
  Assert(Range.Size = NumGlyphs);
  Offsets := nil;
  CopyGlyphs(Source, Range, 0);
end;

{ for text from right to left }
procedure TShapeResultRun.ReverseGlyphs;
var
  I, J: LongInt;
  Glyph: THarfBuzzRunGlyphData;
  Offset: TGlyphOffset;
begin
  for I := 0 to NumGlyphs div 2 - 1 do
  begin
    J := NumGlyphs - 1 - I;
    Glyph := Glyphs[I];
    Glyphs[I] := Glyphs[J];
    Glyphs[J] := Glyph;
    if Offsets <> nil then
    begin
      Offset := Offsets[I];
      Offsets[I] := Offsets[J];
      Offsets[J] := Offset;
    end;
  end;
end;

{ cuts off the glyphs behind NewSize }
procedure TShapeResultRun.Shrink(NewSize: LongInt);
begin
  SetLength(Glyphs, NewSize);
  if Offsets <> nil then
    SetLength(Offsets, NewSize);
end;

function TShapeResultRun.AllGlyphs: TGlyphDataRange;
begin
  Result.Start := 0;
  Result.Size := NumGlyphs;
end;

{ From right to left the result is one more than the place of that glyph, and Range.Start if there is none }
function TShapeResultRun.LowerBound(const Range: TGlyphDataRange; Index: LongInt): LongInt;
var Low, High, Middle: LongInt;
begin
  Low := Range.Start;
  High := Range.Start + Range.Size;
  { halves the range until one place is left }
  while Low < High do
  begin
    Middle := (Low + High) div 2;
    { from right to left the numbers go down }
    if (Glyphs[Middle].CharacterIndex < Index) = IsLtr then
      Low := Middle + 1
    else
      High := Middle;
  end;
  Result := Low;
end;

{ the borders are found one by one; which is first depends on the direction }
function TShapeResultRun.FindGlyphDataRange(const Range: TGlyphDataRange;
  StartCharacter, EndCharacter: LongInt): TGlyphDataRange;
var Start, Finish: LongInt;
begin
  Start := LowerBound(Range, StartCharacter);
  Finish := LowerBound(Range, EndCharacter);
  { the list goes in the order of the text }
  if IsLtr then
  begin
    Result.Start := Start;
    Result.Size := Max(Finish - Start, 0);
  end
  else
  begin
    Result.Start := Finish;
    Result.Size := Max(Start - Finish, 0);
  end;
end;

{ a run of its own with the characters from Start to End_ }
function TShapeResultRun.CreateSubRun(Start, End_: LongInt): TShapeResultRun;
var
  Range: TGlyphDataRange;
  Total: TInlineLayoutUnit;
  I: LongInt;
begin
  { which glyphs show them }
  Range := FindGlyphDataRange(AllGlyphs, Start, End_);
  if Range.Size = 0 then
    Exit(nil);
  Result := TShapeResultRun.Create(FFontData, FDirection, FRotation, FScript, FStartIndex + Start, Range.Size,
    Min(End_ - Start, FNumCharacters));
  Result.CopyFromRange(Self, Range);
  Total := 0;
  for I := 0 to Result.NumGlyphs - 1 do
  begin
    { they count from the new beginning }
    Result.Glyphs[I].CharacterIndex := Result.Glyphs[I].CharacterIndex - Start;
    Inc(Total, Result.Glyphs[I].Advance);
  end;
  Result.FWidth := InlineUnitToFloat(Total);
end;

{ one run of both, or nil if they differ in anything or would be too long }
function TShapeResultRun.MergeIfPossible(Other: TShapeResultRun): TShapeResultRun;
var I, First, OwnFirst: LongInt;
begin
  { it must follow directly, and be drawn in the same way }
  if (FStartIndex + FNumCharacters <> Other.FStartIndex) or (FRotation <> Other.FRotation) or
    (FFontData <> Other.FFontData) or (FDirection <> Other.FDirection) or (FScript <> Other.FScript) or
    (NumGlyphs + Other.NumGlyphs >= kMaxGlyphCharacterIndex + 1) then
    Exit(nil);
  Result := TShapeResultRun.Create(FFontData, FDirection, FRotation, FScript, FStartIndex, NumGlyphs + Other.NumGlyphs,
    FNumCharacters + Other.FNumCharacters);
  { what comes later in the text stands at the left }
  if IsRtl then
  begin
    First := 0;
    OwnFirst := Other.NumGlyphs;
  end
  else
  begin
    First := NumGlyphs;
    OwnFirst := 0;
  end;
  Result.CopyGlyphs(Self, AllGlyphs, OwnFirst);
  Result.CopyGlyphs(Other, Other.AllGlyphs, First);
  { they count from the beginning of the first run now }
  for I := First to First + Other.NumGlyphs - 1 do
    Result.Glyphs[I].CharacterIndex := Result.Glyphs[I].CharacterIndex + Other.FStartIndex - FStartIndex;
  Result.FWidth := FWidth + Other.FWidth;
end;

{ the next place where the text can be cut without shaping it again }
function TShapeResultRun.NextSafeToBreakOffset(Offset: LongInt): LongInt;
var
  I: LongInt;
  Glyph: PHarfBuzzRunGlyphData;
begin
  for I := 0 to NumGlyphs - 1 do
  begin
    { through the glyphs in the order of the text }
    if IsLtr then
      Glyph := @Glyphs[I]
    else
      Glyph := @Glyphs[NumGlyphs - 1 - I];
    if Glyph.IsSafeToBreakBefore and (Glyph.CharacterIndex >= Offset) then
      Exit(Glyph.CharacterIndex);
  end;
  Result := FNumCharacters;
end;

{ the last such place up to Offset }
function TShapeResultRun.PreviousSafeToBreakOffset(Offset: LongInt): LongInt;
var
  I: LongInt;
  Glyph: PHarfBuzzRunGlyphData;
begin
  if Offset >= FNumCharacters then
    Exit(FNumCharacters);
  for I := 0 to NumGlyphs - 1 do
  begin
    if IsRtl then
      Glyph := @Glyphs[I]
    else
      Glyph := @Glyphs[NumGlyphs - 1 - I];
    if Glyph.IsSafeToBreakBefore and (Glyph.CharacterIndex <= Offset) then
      Exit(Glyph.CharacterIndex);
  end;
  Result := 0;
end;

{ a place counted from the left, turned into one of the text }
function TShapeResultRun.XPositionForVisualOffset(Offset: LongInt; Adjust: TAdjustMidCluster): Single;
begin
  if IsRtl then
    Offset := FNumCharacters - Offset - 1;
  Result := XPositionForOffset(Offset, Adjust);
end;

{ how many letters as a reader counts them; each character has the number of its
  letter }
function TShapeResultRun.NumGraphemes(Start, End_: LongInt): LongInt;
begin
  if (FGraphemes = nil) or (Start >= FNumCharacters) then
    Exit(0);
  Assert((Start < End_) and (End_ <= FNumCharacters));
  Result := FGraphemes[End_ - 1] - FGraphemes[Start] + 1;
end;

{ how far from the left the character is }
function TShapeResultRun.XPositionForOffset(Offset: LongInt; Adjust: TAdjustMidCluster): Single;
var
  I, Current, SequenceStart, SequenceEnd, Graphemes, NextOffset, ToOffset: LongInt;
  SequenceAdvance, Position: TInlineLayoutUnit;
  IsAtStart: Boolean;
begin
  SequenceStart := 0;
  SequenceEnd := FNumCharacters;
  if IsRtl then
    SequenceStart := FNumCharacters;
  SequenceAdvance := 0;
  Position := 0;
  { the glyphs of the cluster that Offset is in }
  for I := 0 to NumGlyphs - 1 do
  begin
    Current := Glyphs[I].CharacterIndex;
    { still the same cluster }
    if SequenceStart = Current then
    begin
      Inc(SequenceAdvance, Glyphs[I].Advance);
      Continue;
    end;
    { did the cluster that just ended have it? }
    if IsLtr then
    begin
      if (SequenceStart <= Offset) and (Offset < Current) then
      begin
        SequenceEnd := Current;
        Break;
      end;
      SequenceEnd := FNumCharacters;
    end
    else
    begin
      if (SequenceStart <= Offset) and (Offset < SequenceEnd) then
        Break;
      SequenceEnd := SequenceStart;
    end;
    SequenceStart := Current;
    { no: it is left behind }
    Inc(Position, SequenceAdvance);
    SequenceAdvance := Glyphs[I].Advance;
  end;
  { the place is not inside of a cluster }
  IsAtStart := Offset = SequenceStart;
  { a ligature of several characters is divided equally }
  Graphemes := NumGraphemes(SequenceStart, SequenceEnd);
  if Graphemes > 1 then
  begin
    NextOffset := Offset + Ord(Offset <> FNumCharacters);
    ToOffset := NumGraphemes(SequenceStart, NextOffset) - 1;
    if Offset > 0 then
      IsAtStart := NumGraphemes(Offset - 1, NextOffset) <> 1;
    SequenceAdvance := SequenceAdvance div Graphemes;
    if IsRtl then
      ToOffset := Graphemes - ToOffset - 1;
    Inc(Position, SequenceAdvance * ToOffset);
  end;
  { a place inside of a letter goes to one of its sides }
  if (Adjust = kAdjustToEnd) and not IsAtStart then
    if IsLtr then
      Inc(Position, SequenceAdvance)
    else
      Dec(Position, SequenceAdvance);
  { from right to left a letter begins at its right side }
  if IsRtl then
    Inc(Position, SequenceAdvance);
  Result := InlineUnitToFloat(Position);
end;

{ the other way round: which characters are at TargetX }
procedure TShapeResultRun.CharacterIndexForXPosition(TargetX: Single; BreakGlyphs: Boolean; out Left, Right: LongInt;
  out OriginX, Advance: Single);
var
  I, Current, SequenceStart, SequenceEnd, Graphemes, Step, FinalSize: LongInt;
  UnitSize: Single;
begin
  OriginX := 0;
  Advance := 0;
  SequenceStart := 0;
  SequenceEnd := FNumCharacters;
  if IsRtl then
    SequenceStart := FNumCharacters;
  { the first cluster that goes beyond it }
  for I := 0 to NumGlyphs - 1 do
  begin
    Current := Glyphs[I].CharacterIndex;
    if SequenceStart = Current then
    begin
      Advance := Advance + InlineUnitToFloat(Glyphs[I].Advance);
      Continue;
    end;
    if OriginX + Advance > TargetX then
    begin
      if IsLtr then
        SequenceEnd := Current;
      Break;
    end;
    if IsRtl then
      SequenceEnd := SequenceStart;
    SequenceStart := Current;
    OriginX := OriginX + Advance;
    Advance := InlineUnitToFloat(Glyphs[I].Advance);
  end;
  { inside of a ligature, each letter gets the same part of its width }
  if BreakGlyphs and (SequenceEnd > SequenceStart) then
  begin
    Graphemes := NumGraphemes(SequenceStart, SequenceEnd);
    if Graphemes > 1 then
    begin
      UnitSize := Advance / Graphemes;
      { how many letters of it are left of the place }
      Step := Floor((TargetX - OriginX) / UnitSize);
      FinalSize := (SequenceEnd - SequenceStart) div Graphemes;
      OriginX := OriginX + UnitSize * Step;
      if IsLtr then
      begin
        Inc(SequenceStart, Step);
        SequenceEnd := SequenceStart + FinalSize;
      end
      else
      begin
        Dec(SequenceEnd, Step);
        SequenceStart := SequenceEnd - FinalSize;
      end;
      Advance := UnitSize;
    end;
  end;
  { from right to left the character before is at the right }
  if IsLtr then
  begin
    Left := SequenceStart;
    Right := SequenceEnd;
  end
  else
  begin
    Left := SequenceEnd;
    Right := SequenceStart;
  end;
end;

{ A run may be too long for the 15 bits of CharacterIndex, or have too many glyphs. What is left over goes to another }
procedure TShapeResultRun.LimitNumGlyphs(StartGlyph: LongInt; var NumGlyphs_: LongInt; out NumGlyphsRemoved: LongInt;
  Infos: PHbGlyphInfo);
var
  First: PHbGlyphInfo;
  Count, OldCount, StartCluster: LongInt;
  EndCluster: LongWord;

  { how many from the first on are at most so far away from it }
  function CountWithin(Distance: LongWord): LongInt;
  var Low, High, Middle: LongInt;
  begin
    Low := 0;
    High := Count;
    while Low < High do
    begin
      Middle := (Low + High) div 2;
      if Abs(Int64(First[Middle].Cluster) - First[0].Cluster) <= Distance then
        Low := Middle + 1
      else
        High := Middle;
    end;
    Result := Low;
  end;

begin
  Count := NumGlyphs_;
  Assert(Count > 0);
  First := Infos + StartGlyph;
  if IsLtr then
    StartCluster := First[0].Cluster
  else
    StartCluster := First[Count - 1].Cluster;
  if Abs(Int64(First[Count - 1].Cluster) - First[0].Cluster) > kMaxGlyphCharacterIndex then
  begin
    { where the 15 bits are used up }
    Count := CountWithin(kMaxGlyphCharacterIndex);
    if IsLtr then
      FNumCharacters := First[Count].Cluster - First[0].Cluster
    else
    begin
      StartCluster := First[Count - 1].Cluster;
      FStartIndex := StartCluster;
      FNumCharacters := First[0].Cluster - First[Count].Cluster;
    end;
  end;
  NumGlyphsRemoved := 0;
  { now the number of glyphs }
  if Count > kMaxRunGlyphs then
  begin
    OldCount := Count;
    Count := kMaxRunGlyphs;
    { a cluster must stay together }
    EndCluster := First[Count].Cluster;
    while (Count > 0) and (First[Count - 1].Cluster = EndCluster) do
      Dec(Count);
    { one huge cluster can't be kept: the glyphs that are too many are dropped }
    if Count = 0 then
    begin
      Count := kMaxRunGlyphs;
      NumGlyphsRemoved := OldCount - Count;
    end
    else if IsLtr then
      FNumCharacters := LongInt(EndCluster) - StartCluster
    else
    begin
      FNumCharacters := First[0].Cluster - EndCluster;
      FStartIndex := First[Count - 1].Cluster;
    end;
  end;
  { almost always nothing was too long }
  if Count = NumGlyphs_ then
    Exit;
  Shrink(Count);
  NumGlyphs_ := Count;
end;

{ ------------------------------------------------ TShapeResultPart --- }

{ as in a run, but only in the glyphs of this part }
function TShapeResultPart.PreviousSafeToBreakOffset(AnOffset: LongInt): LongInt;
var
  I: LongInt;
  Glyph: PHarfBuzzRunGlyphData;
begin
  if AnOffset >= NumCharacters then
    Exit(NumCharacters);
  { the glyphs count from the beginning of the whole run }
  Inc(AnOffset, Offset);
  for I := 0 to Range.Size - 1 do
  begin
    if Run.IsRtl then
      Glyph := @Run.Glyphs[Range.Start + I]
    else
      Glyph := @Run.Glyphs[Range.Start + Range.Size - 1 - I];
    if Glyph.IsSafeToBreakBefore and (Glyph.CharacterIndex <= AnOffset) then
      Exit(Glyph.CharacterIndex - Offset);
  end;
  Result := 0;
end;

{ ------------------------------------------------ TShapeResultBase --- }

function TShapeResultBase.EndIndex: LongInt;
begin
  Result := StartIndex + FNumCharacters;
end;

{ rounded up, so that the text surely has room }
function TShapeResultBase.SnappedWidth: TLayoutUnit;
begin
  Result := TLayoutUnit.FromFloatCeil(FWidth);
end;

function TShapeResultBase.IsLtr: Boolean;
begin
  Result := FDirection = TTextDirection.kLtr;
end;

function TShapeResultBase.IsRtl: Boolean;
begin
  Result := FDirection = TTextDirection.kRtl;
end;

{ of all parts together }
function TShapeResultBase.NumGlyphs: LongInt;
var
  I: LongInt;
  Part: TShapeResultPart;
begin
  Result := 0;
  for I := 0 to PartCount - 1 do
  begin
    GetPart(I, Part);
    Inc(Result, Part.Range.Size);
  end;
end;

function TShapeResultBase.ForEachGlyph(InitialAdvance: Single; Callback: TGlyphCallback): Single;
begin
  Result := ForEachGlyph(InitialAdvance, 0, kEndOfShapeResult, Callback);
end;

{ calls back for the glyphs of the characters from From to To_, with the width
  of all before }
function TShapeResultBase.ForEachGlyph(InitialAdvance: Single; From, To_: LongInt; Callback: TGlyphCallback): Single;
var
  I, J, Index, IndexOffset: LongInt;
  Part: TShapeResultPart;
  Total: TInlineLayoutUnit;
  Glyph: PHarfBuzzRunGlyphData;
  Offset: TGlyphOffset;
begin
  Result := InitialAdvance;
  Offset := TGlyphOffset.Create(0, 0);
  for I := 0 to PartCount - 1 do
  begin
    GetPart(I, Part);
    Total := InlineUnitFromFloatRound(Result);
    { turns the number in the run into one of the text }
    IndexOffset := Part.StartIndex + FIndexOffset - Part.Offset;
    for J := Part.Range.Start to Part.Range.Start + Part.Range.Size - 1 do
    begin
      Glyph := @Part.Run.Glyphs[J];
      Index := Glyph.CharacterIndex + IndexOffset;
      { behind the last that is wanted, in this direction }
      if Part.Run.IsLtr and (Index >= To_) or Part.Run.IsRtl and (Index < From) then
        Break;
      if (Index >= From) and (Index < To_) then
      begin
        if Part.Run.Offsets <> nil then
          Offset := Part.Run.Offsets[J]
        else
          { it is where it would be anyhow }
          Offset := TGlyphOffset.Create(0, 0);
        Callback(Index, Glyph.Glyph, Offset, InlineUnitToFloat(Total), Part.Run.IsHorizontal, Part.Run.CanvasRotation,
          Part.Run.FontData);
      end;
      { those that are not wanted take their room too }
      Inc(Total, Glyph.Advance);
    end;
    Result := InlineUnitToFloat(Total);
  end;
end;

{ calls back for each cluster, with the number of letters in it: needed for the
  marks of text-emphasis }
function TShapeResultBase.ForEachGraphemeClusters(const Text: TStringView16; InitialAdvance: Single;
  From, To_, IndexOffset: LongInt; Callback: TGraphemeClusterCallback): Single;
var
  I, J, Count, Offset, Index, ClusterStart, ClusterEnd, Graphemes: LongInt;
  Part: TShapeResultPart;
  Glyphs: PHarfBuzzRunGlyphData;
  ClusterAdvance: Single;
  IsRunEnd, IsLatin1: Boolean;
begin
  Result := InitialAdvance;
  IsLatin1 := IsLatin1Text(Text);
  for I := 0 to PartCount - 1 do
  begin
    GetPart(I, Part);
    Count := Part.Range.Size;
    { a run can lose all glyphs when a view is cut }
    if Count = 0 then
      Continue;
    Glyphs := @Part.Run.Glyphs[Part.Range.Start];
    Offset := Part.StartIndex + FIndexOffset - Part.Offset + IndexOffset;
    ClusterAdvance := 0;
    { where the first cluster begins, seen from its left }
    if IsRtl then
      ClusterStart := Part.NumCharacters + Part.Offset + Offset
    else
      ClusterStart := Glyphs[0].CharacterIndex + Offset;
    for J := 0 to Count - 1 do
    begin
      Index := Glyphs[J].CharacterIndex + Offset;
      Assert(Index < Text.Len);
      { not wanted, but its room counts }
      if (Index < From) or (Index >= To_) then
      begin
        Result := Result + InlineUnitToFloat(Glyphs[J].Advance);
        if IsRtl then
          Dec(ClusterStart)
        else
          Inc(ClusterStart);
        Continue;
      end;
      { Chromium takes each glyph for one character then }
      if IsLatin1 then
      begin
        Callback(Index, Result, 1, InlineUnitToFloat(Glyphs[J].Advance), Part.Run.CanvasRotation);
        Result := Result + InlineUnitToFloat(Glyphs[J].Advance);
        Continue;
      end;
      IsRunEnd := J + 1 = Count;
      ClusterAdvance := ClusterAdvance + InlineUnitToFloat(Glyphs[J].Advance);
      { the cluster has more glyphs }
      if not IsRunEnd and (Glyphs[J + 1].CharacterIndex + Offset = Index) then
        Continue;
      { the next cluster, or the end of the run, is where this one ends }
      if IsRtl then
        ClusterEnd := Index
      else if IsRunEnd then
        ClusterEnd := Part.NumCharacters + Part.Offset + Offset
      else
        ClusterEnd := Glyphs[J + 1].CharacterIndex + Offset;
      { the letters are counted in the text itself }
      Graphemes := NumGraphemeClusters(SV(Text.Data + Min(ClusterStart, ClusterEnd), Abs(ClusterEnd - ClusterStart)));
      if (Graphemes = 0) or (ClusterAdvance = 0) then
        Continue;
      Callback(Index, Result, Graphemes, ClusterAdvance, Part.Run.CanvasRotation);
      Result := Result + ClusterAdvance;
      ClusterStart := ClusterEnd;
      ClusterAdvance := 0;
    end;
  end;
end;

{ what the letters of one part really cover, which can be more than their
  widths }
procedure TShapeResultBase.ComputePartInkBounds(const Part: TShapeResultPart; RunAdvance: Single;
  var InkBounds: TRectF);
var
  I: LongInt;
  Run: TShapeResultRun;
  Bounds: TRectF;
  MinX, MinY, MaxX, MaxY, Value: Single;
  Origin: TInlineLayoutUnit;
  IsFirst: Boolean;
  Adjust: LongInt;
begin
  Run := Part.Run;
  Origin := InlineUnitFromFloatCeil(RunAdvance);
  IsFirst := True;
  MinX := 0;
  MinY := 0;
  MaxX := 0;
  MaxY := 0;
  for I := Part.Range.Start to Part.Range.Start + Part.Range.Size - 1 do
  begin
    Bounds := Run.FontData.BoundsForGlyph(Run.Glyphs[I].Glyph);
    { a space covers nothing }
    if not Bounds.IsEmpty then
    begin
      { along the line by all letters before it }
      if Run.IsHorizontal then
        Bounds.X := Bounds.X + InlineUnitToFloat(Origin)
      else
        Bounds.Y := Bounds.Y + InlineUnitToFloat(Origin);
      { marks are moved to their letter }
      if Run.Offsets <> nil then
        Bounds.Offset(Run.Offsets[I]);
      if IsFirst then
      begin
        MinX := Bounds.X;
        MinY := Bounds.Y;
        MaxX := Bounds.Right;
        MaxY := Bounds.Bottom;
        IsFirst := False;
      end
      else
      begin
        MinX := Min(MinX, Bounds.X);
        MinY := Min(MinY, Bounds.Y);
        MaxX := Max(MaxX, Bounds.Right);
        MaxY := Max(MaxY, Bounds.Bottom);
      end;
    end;
    Inc(Origin, Run.Glyphs[I].Advance);
  end;
  if not Run.IsHorizontal then
  begin
    { a line goes from left to right, however it is written }
    Value := MinX;
    MinX := MinY;
    MinY := Value;
    Value := MaxX;
    MaxX := MaxY;
    MaxY := Value;
    Adjust := Run.FontData.FontMetrics.AscentTo(kCentralBaseline) - Run.FontData.FontMetrics.Ascent;
    MinY := MinY + Adjust;
    MaxY := MaxY + Adjust;
  end;
  { joined with the parts before }
  InkBounds.Union(TRectF.Create(MinX, MinY, MaxX - MinX, MaxY - MinY));
end;

{ all parts next to each other }
function TShapeResultBase.ComputeInkBounds: TRectF;
var
  I: LongInt;
  Part: TShapeResultPart;
  Advance: Single;
begin
  Result := TRectF.Create(0, 0, 0, 0);
  Advance := 0;
  for I := 0 to PartCount - 1 do
  begin
    GetPart(I, Part);
    ComputePartInkBounds(Part, Advance, Result);
    Advance := Advance + Part.Width;
  end;
end;

{ the list has only a few fonts, so it is searched each time }
function TShapeResultBase.UsedFonts: TArray<TSimpleFontData>;
var
  I, J: LongInt;
  Part: TShapeResultPart;
begin
  Result := nil;
  for I := 0 to PartCount - 1 do
  begin
    GetPart(I, Part);
    if Part.Run.FontData = nil then
      Continue;
    J := High(Result);
    while (J >= 0) and (Result[J] <> Part.Run.FontData) do
      Dec(J);
    if J < 0 then
      Insert(Part.Run.FontData, Result, Length(Result));
  end;
end;

function TShapeResultBase.GetRunFontData: TArray<TRunFontData>;
var
  I: LongInt;
  Part: TShapeResultPart;
begin
  Result := nil;
  SetLength(Result, PartCount);
  for I := 0 to High(Result) do
  begin
    GetPart(I, Part);
    Result[I].FontData := Part.Run.FontData;
    Result[I].GlyphCount := Part.Range.Size;
  end;
end;

{ ---------------------------------------------------- TShapeResult --- }

constructor TShapeResult.Create(AStartIndex, ANumCharacters: LongInt; ADirection: TTextDirection);
begin
  inherited Create;
  FStartIndex := AStartIndex;
  FNumCharacters := ANumCharacters;
  FDirection := ADirection;
end;

{ a real copy: the glyphs can be changed without a change to the original }
constructor TShapeResult.CreateCopy(Source: TShapeResult);
var I: LongInt;
begin
  Create(Source.FStartIndex, Source.FNumCharacters, Source.FDirection);
  FWidth := Source.FWidth;
  FHasVerticalOffsets := Source.FHasVerticalOffsets;
  FIsAppliedSpacing := Source.FIsAppliedSpacing;
  SetLength(FRuns, Length(Source.FRuns));
  for I := 0 to High(FRuns) do
    FRuns[I] := TShapeResultRun.CreateCopy(Source.FRuns[I]);
end;

{ Each is as wide as is left to the next stop. All after the first are as wide as a tab }
class function TShapeResult.CreateForTabulationCharacters(Font: TFont; ADirection: TTextDirection;
  const TabSize: TTabSize; Position: Single; AStartIndex, Length_: LongInt): TShapeResult;
var
  FontData: TSimpleFontData;
  Run: TShapeResultRun;
  HbDirection: THbDirection;
  I, Count, Index: LongInt;
  Advance: TTextRunLayoutUnit;
  RunWidth: TInlineLayoutUnit;
begin
  FontData := Font.PrimaryFontForTabSize;
  Result := TShapeResult.Create(AStartIndex, Length_, ADirection);
  Result.FHasVerticalOffsets := FontData.PlatformData.IsVerticalAnyUpright;
  if ADirection = TTextDirection.kLtr then
    HbDirection := kHbLtr
  else
    HbDirection := kHbRtl;
  { the first tab goes only to the next stop }
  Advance := TextRunUnitFromFloatRound(Font.TabWidth(FontData, TabSize, Position));
  { more than one run if there are too many }
  repeat
    Count := Min(Length_, kMaxRunGlyphs);
    Run := TShapeResultRun.Create(FontData, HbDirection, kRegularRotation, HbTag('Zyyy'), AStartIndex, Count, Count);
    RunWidth := 0;
    for I := 0 to Count - 1 do
    begin
      { all others are a whole tab wide }
      if I = 1 then
        Advance := TextRunUnitFromFloatRound(Font.TabWidth(FontData, TabSize));
      Index := I;
      if ADirection = TTextDirection.kRtl then
        Index := Length_ - 1 - I;
      Run.Glyphs[I] := THarfBuzzRunGlyphData.Create(FontData.SpaceGlyph, Index, True, Advance);
      Inc(RunWidth, Advance);
    end;
    Run.FWidth := InlineUnitToFloat(RunWidth);
    Result.FWidth := Result.FWidth + Run.FWidth;
    Insert(Run, Result.FRuns, Length(Result.FRuns));
    Dec(Length_, Count);
    Inc(AStartIndex, Count);
  until Length_ = 0;
end;

{ all spaces together have the width AWidth: the first gets it, the others have
  none }
class function TShapeResult.CreateForSpaces(Font: TFont; ADirection: TTextDirection; AStartIndex, Length_: LongInt;
  AWidth: Single): TShapeResult;
var
  FontData: TSimpleFontData;
  Run: TShapeResultRun;
  HbDirection: THbDirection;
  I, Index: LongInt;
  Advance: TTextRunLayoutUnit;
begin
  FontData := Font.PrimaryFont;
  Result := TShapeResult.Create(AStartIndex, Length_, ADirection);
  Result.FHasVerticalOffsets := FontData.PlatformData.IsVerticalAnyUpright;
  if ADirection = TTextDirection.kLtr then
    HbDirection := kHbLtr
  else
    HbDirection := kHbRtl;
  Run := TShapeResultRun.Create(FontData, HbDirection, kRegularRotation, HbTag('Zyyy'), AStartIndex, Length_, Length_);
  Run.FWidth := AWidth;
  Result.FWidth := AWidth;
  Advance := TextRunUnitFromFloatRound(AWidth);
  for I := 0 to Run.NumGlyphs - 1 do
  begin
    Index := I;
    if ADirection = TTextDirection.kRtl then
      Index := Run.NumGlyphs - 1 - I;
    Run.Glyphs[I] := THarfBuzzRunGlyphData.Create(FontData.SpaceGlyph, Index, True, Advance);
    Advance := 0;
  end;
  Insert(Run, Result.FRuns, 0);
end;

procedure TShapeResult.Trace(Visitor: TVisitor);
var Run: TShapeResultRun;
begin
  for Run in FRuns do
    Visitor.Trace(Run);
  inherited;
end;

function TShapeResult.GetStartIndex: LongInt;
begin
  Result := FStartIndex;
end;

{ a run counts from the left, as they are seen }
function TShapeResult.GetRun(I: LongInt): TShapeResultRun;
begin
  Result := FRuns[I];
end;

function TShapeResult.PartCount: LongInt;
begin
  Result := Length(FRuns);
end;

{ a run is a part that has all of its glyphs }
procedure TShapeResult.GetPart(I: LongInt; out Part: TShapeResultPart);
begin
  Part.Run := FRuns[I];
  Part.Range := Part.Run.AllGlyphs;
  Part.StartIndex := Part.Run.FStartIndex;
  Part.Offset := 0;
  Part.NumCharacters := Part.Run.FNumCharacters;
  Part.Width := Part.Run.FWidth;
end;

{ takes the glyphs from HarfBuzz, and the places turned to pixels that go down }
procedure TShapeResult.ComputeGlyphPositions(Run: TShapeResultRun; StartGlyph, NumGlyphs_: LongInt;
  Buffer: THarfBuzzBuffer);
var
  I, Neighbour: LongInt;
  Info: PHbGlyphInfo;
  Pos: PHbGlyphPosition;
  Advance: TTextRunLayoutUnit;
  Total: TInlineLayoutUnit;
  IsSafe: Boolean;
begin
  Total := 0;
  { vertical text always has some }
  FHasVerticalOffsets := FHasVerticalOffsets or not Run.IsHorizontal;
  for I := 0 to NumGlyphs_ - 1 do
  begin
    Info := Buffer.Info + StartGlyph + I;
    Pos := Buffer.Pos + StartGlyph + I;
    if Run.IsHorizontal then
      Advance := Pos.XAdvance
    else
      Advance := -Pos.YAdvance;
    { its neighbour in the text, before it }
    if IsLtr then
      Neighbour := I - 1
    else
      Neighbour := I + 1;
    IsSafe := (Neighbour < 0) or (Neighbour = NumGlyphs_) or
      { not inside of a cluster, and HarfBuzz says that the glyphs don't depend
        on each other }
      (Info.Cluster <> Buffer.Info[StartGlyph + Neighbour].Cluster) and (Info.Mask and kHbUnsafeToBreak = 0);
    Run.Glyphs[I] := THarfBuzzRunGlyphData.Create(Info.Codepoint, LongInt(Info.Cluster) - Run.FStartIndex, IsSafe,
      Advance);
    { only then is the list of offsets needed }
    if (Pos.XOffset <> 0) or (Pos.YOffset <> 0) then
    begin
      if Pos.YOffset <> 0 then
        FHasVerticalOffsets := True;
      Run.SetOffsetAt(I, TGlyphOffset.Create(InlineUnitToFloat(Pos.XOffset), -InlineUnitToFloat(Pos.YOffset)));
    end;
    Inc(Total, Advance);
  end;
  { widths below zero would confuse the line }
  if Total < 0 then
    Total := 0;
  Run.FWidth := InlineUnitToFloat(Total);
end;

{ the run gets as many as it can hold; the rest needs another }
procedure TShapeResult.InsertRun(Run: TShapeResultRun; StartGlyph, NumGlyphs_: LongInt; out NextStartGlyph: LongInt;
  Buffer: THarfBuzzBuffer);
var Removed: LongInt;
begin
  Run.LimitNumGlyphs(StartGlyph, NumGlyphs_, Removed, Buffer.Info);
  NextStartGlyph := StartGlyph + Run.NumGlyphs + Removed;
  ComputeGlyphPositions(Run, StartGlyph, NumGlyphs_, Buffer);
  FWidth := FWidth + Run.FWidth;
  InsertRunSorted(Run);
end;

{ fonts are tried one after the other, so pieces don't come in the order of the
  text }
procedure TShapeResult.InsertRunSorted(Run: TShapeResultRun);
var I: LongInt;
begin
  { almost always it is the last }
  I := Length(FRuns);
  while (I > 0) and ((Run.IsLtr and (FRuns[I - 1].FStartIndex >= Run.FStartIndex)) or
    (Run.IsRtl and (FRuns[I - 1].FStartIndex <= Run.FStartIndex))) do
    Dec(I);
  Insert(Run, FRuns, I);
end;

{ one glyph for each character, without a font }
function TShapeResult.InsertRunForTesting(AStartIndex, ANumCharacters: LongInt; ADirection: TTextDirection;
  const SafeBreakOffsets: array of LongInt): TShapeResultRun;
const Directions: array[TTextDirection] of THbDirection = (kHbLtr, kHbRtl);
var I: LongInt;
begin
  Result := TShapeResultRun.Create(nil, Directions[ADirection], kRegularRotation, HbTag('Zyyy'), AStartIndex,
    ANumCharacters, ANumCharacters);
  for I := 0 to ANumCharacters - 1 do
    Result.Glyphs[I] := THarfBuzzRunGlyphData.Create(0, I, False, 0);
  for I in SafeBreakOffsets do
    Result.Glyphs[I].IsSafeToBreakBefore := True;
  if IsRtl then
    Result.ReverseGlyphs;
  InsertRunSorted(Result);
end;

function TShapeResult.HasLigatures: Boolean;
var Run: TShapeResultRun;
begin
  for Run in FRuns do
    if Run.HasLigatures then
      Exit(True);
  Result := False;
end;

function TShapeResult.HasFallbackFonts(PrimaryFont: TSimpleFontData): Boolean;
var Run: TShapeResultRun;
begin
  for Run in FRuns do
    if Run.FFontData <> PrimaryFont then
      Exit(True);
  Result := False;
end;

{ finds out where letters begin, once for all runs }
procedure TShapeResult.EnsureGraphemes(const Text: TStringView16);
var Run: TShapeResultRun;
begin
  Assert(Text.Len = FNumCharacters);
  if (FRuns = nil) or (FRuns[0].FGraphemes <> nil) then
    Exit;
  for Run in FRuns do
    Run.FGraphemes := GraphemesClusterList(SV(Text.Data + Run.FStartIndex - FStartIndex, Run.FNumCharacters));
end;

{ whether the first glyph would be the same without the text before }
function TShapeResult.IsStartSafeToBreak: Boolean;
var
  Run: TShapeResultRun;
  Glyph: THarfBuzzRunGlyphData;
begin
  if FRuns = nil then
    Exit(False);
  { the first of the text is the last of the list if it goes from right to
    left }
  if IsLtr then
  begin
    Run := FRuns[0];
    Glyph := Run.Glyphs[0];
  end
  else
  begin
    Run := FRuns[High(FRuns)];
    Glyph := Run.Glyphs[Run.NumGlyphs - 1];
  end;
  Result := Glyph.IsSafeToBreakBefore and (FStartIndex = Run.FStartIndex + Glyph.CharacterIndex);
end;

{ looks for the run that has the character, and asks it }
function TShapeResult.NextSafeToBreakOffset(Index: LongInt): LongInt;
var
  I: LongInt;
  Run: TShapeResultRun;
begin
  for I := 0 to High(FRuns) do
  begin
    Run := FRuns[I];
    if Index >= Run.FStartIndex then
    begin
      if Index - Run.FStartIndex < Run.FNumCharacters then
        Exit(Run.NextSafeToBreakOffset(Index - Run.FStartIndex) + Run.FStartIndex);
      { it is between two runs, where a cut never hurts }
      if IsRtl then
      begin
        if I = 0 then
          Exit(Run.FStartIndex + Run.FNumCharacters);
        Exit(FRuns[I - 1].FStartIndex);
      end;
    end
    else if IsLtr then
      Exit(Run.FStartIndex);
  end;
  Result := EndIndex;
end;

{ the same towards the beginning }
function TShapeResult.PreviousSafeToBreakOffset(Index: LongInt): LongInt;
var
  I: LongInt;
  Run: TShapeResultRun;
begin
  for I := High(FRuns) downto 0 do
  begin
    Run := FRuns[I];
    if Index >= Run.FStartIndex then
    begin
      if Index - Run.FStartIndex <= Run.FNumCharacters then
        Exit(Run.PreviousSafeToBreakOffset(Index - Run.FStartIndex) + Run.FStartIndex);
      if IsLtr then
        Exit(Run.FStartIndex + Run.FNumCharacters);
    end
    else if IsRtl then
    begin
      if I = High(FRuns) then
        Exit(Run.FStartIndex);
      Exit(FRuns[I + 1].FStartIndex + FRuns[I + 1].FNumCharacters);
    end;
  end;
  Result := FStartIndex;
end;

{ marks the places where punctuation was made narrow because of its neighbour }
procedure TShapeResult.AddUnsafeToBreak(const AnOffsets: array of LongInt);
var
  I, J, Offset: LongInt;
  Run: TShapeResultRun;

  { the next place in the order of the glyphs }
  function Current: LongInt;
  begin
    if IsLtr then
      Result := AnOffsets[I]
    else
      Result := AnOffsets[High(AnOffsets) - I];
  end;

begin
  I := 0;
  if Length(AnOffsets) = 0 then
    Exit;
  for Run in FRuns do
  begin
    { the places are in order, so one pass is enough }
    Offset := Current - Run.FStartIndex;
    if (Offset < 0) or (Offset >= Run.FNumCharacters) then
      Continue;
    for J := 0 to Run.NumGlyphs - 1 do
      if Run.Glyphs[J].CharacterIndex = Offset then
      begin
        Run.Glyphs[J].IsSafeToBreakBefore := False;
        Inc(I);
        if I = Length(AnOffsets) then
          Exit;
        Offset := Current - Run.FStartIndex;
        if (Offset < 0) or (Offset >= Run.FNumCharacters) then
          Break;
      end;
  end;
end;

{ the characters left and right of TargetX, and where that cluster is }
procedure TShapeResult.OffsetForPositionInternal(TargetX: Single; BreakGlyphs: Boolean; out Left, Right: LongInt;
  out OriginX, Advance: Single);
var
  Run: TShapeResultRun;
  SoFar: LongInt;
  CurrentX: Single;
begin
  Left := 0;
  Right := 0;
  OriginX := 0;
  Advance := 0;
  SoFar := 0;
  if IsRtl then
    SoFar := FNumCharacters;
  { before the beginning }
  if TargetX <= 0 then
  begin
    Left := SoFar;
    Right := SoFar;
    Exit;
  end;
  CurrentX := 0;
  for Run in FRuns do
  begin
    if IsRtl then
      Dec(SoFar, Run.FNumCharacters);
    { it is in this run }
    if (TargetX - CurrentX >= 0) and (TargetX - CurrentX < Run.FWidth) then
    begin
      Run.CharacterIndexForXPosition(TargetX - CurrentX, BreakGlyphs, Left, Right, OriginX, Advance);
      Inc(Left, SoFar);
      Inc(Right, SoFar);
      OriginX := OriginX + CurrentX;
      Exit;
    end;
    if IsLtr then
      Inc(SoFar, Run.FNumCharacters);
    { on to the next run }
    CurrentX := CurrentX + Run.FWidth;
  end;
  { it is behind the end }
  if IsLtr then
  begin
    Left := SoFar;
    Right := SoFar;
  end;
end;

{ the cluster that lies there }
function TShapeResult.OffsetForPosition(X: Single): LongInt;
var
  Left, Right: LongInt;
  OriginX, Advance: Single;
begin
  OffsetForPositionInternal(X, True, Left, Right, OriginX, Advance);
  if IsLtr or (X = OriginX) then
    Result := Left
  else
    Result := Right;
end;

{ the nearer side of the letter }
function TShapeResult.CaretOffsetForHitTest(X: Single; const Text: TStringView16): LongInt;
var
  Left, Right: LongInt;
  OriginX, Advance: Single;
begin
  EnsureGraphemes(Text);
  OffsetForPositionInternal(X, True, Left, Right, OriginX, Advance);
  if X - OriginX <= Advance / 2 then
    Result := Left
  else
    Result := Right;
end;

{ how much of the text fits into X, without a part of a ligature }
function TShapeResult.OffsetToFit(X: Single; LineDirection: TTextDirection): LongInt;
var
  Left, Right: LongInt;
  OriginX, Advance: Single;
begin
  OffsetForPositionInternal(X, False, Left, Right, OriginX, Advance);
  if (LineDirection = TTextDirection.kLtr) or (X = OriginX) then
    Result := Left
  else
    Result := Right;
end;

{ the width of all before the character }
function TShapeResult.PositionForOffset(Offset: LongInt; Adjust: TAdjustMidCluster): Single;
var
  Run: TShapeResultRun;
  Visual: LongInt;
  X: Single;
begin
  { the runs are walked from left to right }
  Visual := Offset;
  if IsRtl and (Offset < FNumCharacters) then
    Visual := FNumCharacters - Offset - 1;
  X := 0;
  for Run in FRuns do
  begin
    if Visual < Run.FNumCharacters then
      Exit(Run.XPositionForVisualOffset(Visual, Adjust) + X);
    Dec(Visual, Run.FNumCharacters);
    X := X + Run.FWidth;
  end;
  if (Offset = FNumCharacters) and IsLtr then
    Result := FWidth
  else
    Result := 0;
end;

function TShapeResult.CaretPositionForOffset(Offset: LongInt; const Text: TStringView16;
  Adjust: TAdjustMidCluster): Single;
begin
  EnsureGraphemes(Text);
  Result := PositionForOffset(Offset, Adjust);
end;

{ ------------------------------------------------- the same, cached --- }

{ a line breaker asks for places all the time, so a table is worth it }
procedure TShapeResult.EnsurePositionData;
begin
  if FCharacterPosition <> nil then
    Exit;
  SetLength(FCharacterPosition, FNumCharacters);
  ComputePositionData;
end;

{ one entry for each character, in the order in which they are seen }
procedure TShapeResult.ComputePositionData;
var
  Run: TShapeResultRun;
  Glyph: PHarfBuzzRunGlyphData;
  I, Next, Index: LongInt;
  Total: TInlineLayoutUnit;
  Last: TLayoutUnit;

  { characters without a glyph are where the one before them is, or the one after them }
  procedure FillTo(End_: LongInt);
  var
    J: LongInt;
    X: TLayoutUnit;
  begin
    X := Last;
    if IsRtl then
      X := InlineUnitToLayoutUnitCeil(Total);
    for J := Next to End_ - 1 do
    begin
      FCharacterPosition[J].XPosition := X;
      FCharacterPosition[J].IsClusterBase := False;
      FCharacterPosition[J].SafeToBreakBefore := False;
    end;
  end;

begin
  Next := 0;
  Total := 0;
  Last := LayoutUnit(0);
  for Run in FRuns do
    for I := 0 to Run.NumGlyphs - 1 do
    begin
      Glyph := @Run.Glyphs[I];
      Index := Run.FStartIndex + Glyph.CharacterIndex - FStartIndex;
      if IsRtl then
        Index := FNumCharacters - Index - 1;
      { only the first glyph of a cluster counts }
      if Next <= Index then
      begin
        FillTo(Index);
        Last := InlineUnitToLayoutUnitCeil(Total);
        FCharacterPosition[Index].XPosition := Last;
        FCharacterPosition[Index].IsClusterBase := True;
        FCharacterPosition[Index].SafeToBreakBefore := Glyph.IsSafeToBreakBefore;
      end;
      Inc(Total, Glyph.Advance);
      Next := Index + 1;
    end;
  FillTo(FNumCharacters);
  FWidth := InlineUnitToFloat(Total);
end;

{ halves the table until the place is found }
function TShapeResult.CachedOffsetForPosition(const X: TLayoutUnit): LongInt;
var Count, Low, High, Middle: LongInt;
begin
  Count := Length(FCharacterPosition);
  if X.RawValue <= 0 then
    Exit(Ord(IsRtl) * Count);
  { behind the end }
  if X.ToFloat >= FWidth then
    Exit(Ord(IsLtr) * Count);
  Low := 0;
  High := Count - 1;
  while Low <= High do
  begin
    Middle := Low + (High - Low) div 2;
    { X lies between this one and the next }
    if (FCharacterPosition[Middle].XPosition <= X) and
      ((Middle + 1 = Count) or (FCharacterPosition[Middle + 1].XPosition > X)) then
    begin
      if IsLtr then
        Exit(Middle);
      if FCharacterPosition[Middle].XPosition = X then
        Exit(Count - Middle);
      Exit(Count - Middle - 1);
    end;
    if X < FCharacterPosition[Middle].XPosition then
      High := Middle - 1
    else
      Low := Middle + 1;
  end;
  Result := 0;
end;

{ the end of the text has no entry of its own }
function TShapeResult.CachedPositionForOffset(Offset: LongInt): TLayoutUnit;
var Count, Visual: LongInt;
begin
  Count := Length(FCharacterPosition);
  if IsLtr then
  begin
    if Offset < Count then
      Exit(FCharacterPosition[Offset].XPosition);
  end
  else
  begin
    if Offset >= Count then
      Exit(LayoutUnit(0));
    { from right to left the right side of the letter is meant }
    for Visual := Count - Offset - 1 to Count - 2 do
      if FCharacterPosition[Visual].IsClusterBase then
        Exit(FCharacterPosition[Visual + 1].XPosition);
  end;
  Result := SnappedWidth;
end;

{ the difference of two places, which count down from right to left }
function TShapeResult.CachedWidth(StartOffset, EndOffset: LongInt): TLayoutUnit;
begin
  Result := CachedPositionForOffset(EndOffset - FStartIndex) - CachedPositionForOffset(StartOffset - FStartIndex);
  if IsRtl then
    Result := -Result;
end;

{ the table has no such places for text from right to left }
function TShapeResult.CachedNextSafeToBreakOffset(Offset: LongInt): LongInt;
var I: LongInt;
begin
  if IsRtl then
    Exit(NextSafeToBreakOffset(Offset));
  for I := Offset - FStartIndex to High(FCharacterPosition) do
    if FCharacterPosition[I].SafeToBreakBefore then
      Exit(FStartIndex + I);
  Result := FStartIndex + Length(FCharacterPosition);
end;

function TShapeResult.CachedPreviousSafeToBreakOffset(Offset: LongInt): LongInt;
var I: LongInt;
begin
  if IsRtl then
    Exit(PreviousSafeToBreakOffset(Offset));
  if Offset - FStartIndex >= Length(FCharacterPosition) then
    Exit(FStartIndex + Length(FCharacterPosition));
  for I := Offset - FStartIndex downto 0 do
    if FCharacterPosition[I].SafeToBreakBefore then
      Exit(FStartIndex + I);
  Result := FStartIndex;
end;

{ ---------------------------------------------- room between letters --- }

{ scripts whose letters hang together, so that room between them would tear
  them }
function IsCursive(Script: THbScript): Boolean;
begin
  Result := (Script = HbTag('Arab')) or (Script = HbTag('Rohg')) or (Script = HbTag('Mand')) or
    (Script = HbTag('Mong')) or (Script = HbTag('Nkoo')) or (Script = HbTag('Phag')) or (Script = HbTag('Syrc'));
end;

{ letter-spacing and justified text both walk over all clusters and make them
  wider }
function TShapeResult.ApplySpacingOrExpansion(var Spacing: TShapeResultSpacing; IsExpansion: Boolean;
  Method: TTextJustify; TextStartOffset: LongInt): TTextRunLayoutUnit;
var
  Run: TShapeResultRun;
  I, Index: LongInt;
  Glyph: PHarfBuzzRunGlyphData;
  Before: TTextRunLayoutUnit;
  RunTotal: TInlineLayoutUnit;
  Total: Single;
  RunIsCursive: Boolean;
begin
  Total := 0;
  Result := 0;
  for Run in FRuns do
  begin
    { it depends on the script only }
    RunIsCursive := IsCursive(Run.FScript);
    RunTotal := 0;
    for I := 0 to Run.NumGlyphs - 1 do
    begin
      Glyph := @Run.Glyphs[I];
      { only after the last glyph of a cluster }
      if (I + 1 < Run.NumGlyphs) and (Glyph.CharacterIndex = Glyph[1].CharacterIndex) then
      begin
        Inc(RunTotal, Glyph.Advance);
        Continue;
      end;
      { the spacing looks at the character itself, so it needs the place in the
        whole text }
      Index := Run.FStartIndex + TextStartOffset + Glyph.CharacterIndex;
      Before := 0;
      if IsExpansion then
        Spacing.ComputeExpansion(Method, Index, Before, Result)
      else
        Result := Spacing.ComputeSpacing(Index, RunIsCursive);
      { the room behind belongs to the letter }
      Glyph.AddAdvance(TextRunUnitAdd(Before, Result));
      Inc(RunTotal, Glyph.Advance);
      { room before it: the letter has to move into its wider place }
      if Before <> 0 then
        if Run.IsHorizontal then
          Run.AddOffsetWidthAt(I, InlineUnitToFloat(Before))
        else
        begin
          Run.AddOffsetHeightAt(I, InlineUnitToFloat(Before));
          FHasVerticalOffsets := True;
        end;
    end;
    Run.FWidth := InlineUnitToFloat(RunTotal);
    Total := Total + Run.FWidth;
  end;
  FWidth := Total;
end;

{ once only, as it would be added twice }
procedure TShapeResult.ApplySpacing(var Spacing: TShapeResultSpacing; TextStartOffset: LongInt);
begin
  Assert(not FIsAppliedSpacing);
  FIsAppliedSpacing := True;
  ApplySpacingOrExpansion(Spacing, False, kJustifyNone, TextStartOffset);
end;

function TShapeResult.ApplyExpansion(Method: TTextJustify; var Spacing: TShapeResultSpacing;
  TextStartOffset: LongInt): TTextRunLayoutUnit;
begin
  Assert(not FIsAppliedSpacing);
  FIsAppliedSpacing := True;
  Result := ApplySpacingOrExpansion(Spacing, True, Method, TextStartOffset);
end;

{ room before the whole text: all goes to the first cluster }
procedure TShapeResult.ApplyLeadingExpansion(const Expansion: TLayoutUnit);
var
  Run: TShapeResultRun;
  I: LongInt;
  Advance: TTextRunLayoutUnit;
  Value: Single;
begin
  if Expansion.RawValue <= 0 then
    Exit;
  Advance := TextRunUnitFromLayoutUnit(Expansion);
  Value := InlineUnitToFloat(Advance);
  for Run in FRuns do
    for I := 0 to Run.NumGlyphs - 1 do
      { the last glyph of that cluster }
      if (I + 1 = Run.NumGlyphs) or (Run.Glyphs[I].CharacterIndex <> Run.Glyphs[I + 1].CharacterIndex) then
      begin
        Run.Glyphs[I].AddAdvance(Advance);
        Run.FWidth := Run.FWidth + Value;
        FWidth := FWidth + Value;
        if Run.IsHorizontal then
          Run.AddOffsetWidthAt(I, Value)
        else
        begin
          Run.AddOffsetHeightAt(I, Value);
          FHasVerticalOffsets := True;
        end;
        Exit;
      end;
end;

{ room behind the whole text: all goes to the last glyph }
procedure TShapeResult.ApplyTrailingExpansion(const Expansion: TLayoutUnit);
var
  I: LongInt;
  Run: TShapeResultRun;
  Advance: TTextRunLayoutUnit;
begin
  if Expansion.RawValue <= 0 then
    Exit;
  Advance := TextRunUnitFromLayoutUnit(Expansion);
  for I := High(FRuns) downto 0 do
  begin
    Run := FRuns[I];
    if Run.NumGlyphs = 0 then
      Continue;
    Run.Glyphs[Run.NumGlyphs - 1].AddAdvance(Advance);
    Run.FWidth := Run.FWidth + InlineUnitToFloat(Advance);
    FWidth := FWidth + InlineUnitToFloat(Advance);
    Exit;
  end;
end;

{ only text with such space has the table }
function TShapeResult.HasAutoSpacingAfter(Offset: LongInt): Boolean;
begin
  Result := (FCharacterPosition <> nil) and (Offset >= FStartIndex) and (Offset < EndIndex) and
    FCharacterPosition[Offset - FStartIndex].HasAutoSpacingAfter;
end;

function TShapeResult.HasAutoSpacingBefore(Offset: LongInt): Boolean;
begin
  Result := HasAutoSpacingAfter(Offset - 1);
end;

{ puts the space between Chinese letters and others next to them }
procedure TShapeResult.ApplyTextAutoSpacing(const AnOffsets: array of TOffsetWithSpacing);
var
  Run: TShapeResultRun;
  Current, I, Last, OffsetInRun, NextIndex: LongInt;
  Item: TOffsetWithSpacing;
  Offset: TGlyphOffset;
  RunTotal: Single;
  IsHere: Boolean;

  { False: there is no other }
  function Advance: Boolean;
  begin
    Inc(Current);
    Result := Current < Length(AnOffsets);
    if Result then
      if IsLtr then
        Item := AnOffsets[Current]
      else
        Item := AnOffsets[High(AnOffsets) - Current];
  end;

begin
  EnsurePositionData;
  Current := -1;
  if not Advance then
    Exit;
  { all glyphs of the first character move }
  if Item.Offset = FStartIndex then
    { there it would be at the end, where it has no use }
    if IsRtl then
      Advance
    else if FRuns <> nil then
    begin
      Run := FRuns[0];
      if Run.IsHorizontal then
        Offset := TGlyphOffset.Create(Item.Spacing, 0)
      else
        Offset := TGlyphOffset.Create(0, Item.Spacing);
      Last := 0;
      for I := 0 to Run.NumGlyphs - 1 do
      begin
        if Run.Glyphs[I].CharacterIndex <> 0 then
          Break;
        Run.SetOffsetAt(I, Offset);
        Last := I;
      end;
      { the last glyph of the cluster takes the room }
      Run.Glyphs[Last].AddAdvance(TextRunUnitFromFloatRound(Item.Spacing));
      if Offset.Y <> 0 then
        FHasVerticalOffsets := True;
      Run.FWidth := Run.FWidth + Item.Spacing;
      Advance;
    end;
  for Run in FRuns do
  begin
    if Current >= Length(AnOffsets) then
      Break;
    { is the place in this run? }
    OffsetInRun := Item.Offset - Run.FStartIndex;
    if (OffsetInRun < 0) or (OffsetInRun > Run.FNumCharacters) then
      Continue;
    RunTotal := 0;
    for I := 0 to Run.NumGlyphs - 1 do
    begin
      if I + 1 < Run.NumGlyphs then
        NextIndex := Run.Glyphs[I + 1].CharacterIndex
      else
        NextIndex := Run.FNumCharacters;
      { the space goes to the glyph before the place, in the order of the text }
      if IsLtr then
        IsHere := (OffsetInRun >= 0) and (NextIndex >= OffsetInRun)
      else if OffsetInRun = Run.FNumCharacters then
        IsHere := I = Run.NumGlyphs - 1
      else
        IsHere := (OffsetInRun < 0) or (NextIndex < OffsetInRun);
      if not IsHere then
        Continue;
      Run.Glyphs[I].AddAdvance(TextRunUnitFromFloatRound(Item.Spacing));
      RunTotal := RunTotal + Item.Spacing;
      { remembered, as it goes away again if the line ends here }
      FCharacterPosition[Item.Offset - 1 - FStartIndex].HasAutoSpacingAfter := True;
      if not Advance then
        Break;
      OffsetInRun := Item.Offset - Run.FStartIndex;
    end;
    Run.FWidth := Run.FWidth + RunTotal;
  end;
  { the places have moved }
  ComputePositionData;
end;

{ a line that ends at such a space doesn't need it }
function TShapeResult.UnapplyAutoSpacing(SpacingWidth: Single; StartOffset, BreakOffset: LongInt): TShapeResult;
var
  I: LongInt;
  Run: TShapeResultRun;
begin
  Result := SubRange(StartOffset, BreakOffset);
  { the last glyph that there is }
  for I := High(Result.FRuns) downto 0 do
  begin
    Run := Result.FRuns[I];
    if Run.NumGlyphs = 0 then
      Continue;
    Run.Glyphs[Run.NumGlyphs - 1].AddAdvance(TextRunUnitFromFloatRound(-SpacingWidth));
    Run.FWidth := Run.FWidth - SpacingWidth;
    Result.FWidth := Result.FWidth - SpacingWidth;
    Break;
  end;
end;

{ the space behind a letter doesn't count at the end of a line, so maybe the
  letter fits }
function TShapeResult.AdjustOffsetForAutoSpacing(SpacingWidth: Single; Offset: LongInt; Position: Single): LongInt;
begin
  Dec(Offset, FStartIndex);
  if IsLtr then
  begin
    Position := Position + SpacingWidth;
    if Offset + 1 < FNumCharacters then
    begin
      if FCharacterPosition[Offset + 1].XPosition.ToFloat <= Position then
        Inc(Offset);
    end
    else if FWidth <= Position then
      Offset := FNumCharacters;
  end
  else
  begin
    Position := Position - SpacingWidth;
    if Offset + 1 < FNumCharacters then
    begin
      if FCharacterPosition[Offset + 1].XPosition.ToFloat >= Position then
        Inc(Offset);
    end
    else if FWidth <= -Position then
      Offset := FNumCharacters;
  end;
  Result := Offset + FStartIndex;
end;

{ ------------------------------------------------------ parts of it --- }

{ text from right to left has the later part at the left, so what came last goes
  first }
procedure TShapeResult.ReorderRtlRuns(SizeBefore: LongInt);
begin
  FRuns := Concat(Copy(FRuns, SizeBefore, Length(FRuns) - SizeBefore), Copy(FRuns, 0, SizeBefore));
end;

procedure TShapeResult.CopyRange(StartOffset, EndOffset: LongInt; Target: TShapeResult);
begin
  CopyRangeInternal(0, StartOffset, EndOffset, Target);
end;

{ each search begins at the run where the last one stopped }
procedure TShapeResult.CopyRanges(const Ranges: array of TShapeRange);
var I, J, RunIndex: LongInt;
begin
  RunIndex := 0;
  for I := 0 to High(Ranges) do
  begin
    J := I;
    if IsRtl then
      J := High(Ranges) - I;
    RunIndex := CopyRangeInternal(RunIndex, Ranges[J].Start, Ranges[J].End_, Ranges[J].Target);
  end;
end;

{ copies what lies between the two places, and returns the run where it
  stopped }
function TShapeResult.CopyRangeInternal(RunIndex, StartOffset, EndOffset: LongInt; Target: TShapeResult): LongInt;
var
  Run, SubRun, Merged: TShapeResultRun;
  IndexDiff, RunStart, RunEnd, SizeBefore: LongInt;
  ShouldMerge, HasGlyphs: Boolean;
begin
  Target.FIsAppliedSpacing := Target.FIsAppliedSpacing or FIsAppliedSpacing;
  { the first piece says where the copy begins in the text }
  if Target.FNumCharacters = 0 then
  begin
    IndexDiff := 0;
    Target.FStartIndex := StartOffset;
  end
  else
    { later pieces are moved so that they follow without a gap }
    IndexDiff := Target.EndIndex - Max(StartOffset, FStartIndex);
  Inc(Target.FNumCharacters, Min(EndOffset, EndIndex) - Max(StartOffset, FStartIndex));
  SizeBefore := Length(Target.FRuns);
  { only the first new run can be joined with the last old one }
  ShouldMerge := SizeBefore > 0;
  HasGlyphs := False;
  while RunIndex < Length(FRuns) do
  begin
    Run := FRuns[RunIndex];
    RunStart := Run.FStartIndex;
    RunEnd := RunStart + Run.FNumCharacters;
    { the run has some of these characters }
    if (StartOffset < RunEnd) and (EndOffset > RunStart) then
    begin
      SubRun := Run.CreateSubRun(Max(StartOffset - RunStart, 0), Min(EndOffset, RunEnd) - RunStart);
      if SubRun <> nil then
      begin
        { to its place in the new text }
        Inc(SubRun.FStartIndex, IndexDiff);
        Target.FWidth := Target.FWidth + SubRun.FWidth;
        HasGlyphs := True;
        Merged := nil;
        if ShouldMerge then
          Merged := Target.FRuns[High(Target.FRuns)].MergeIfPossible(SubRun);
        if Merged <> nil then
          Target.FRuns[High(Target.FRuns)] := Merged
        else
          Insert(SubRun, Target.FRuns, Length(Target.FRuns));
      end;
      ShouldMerge := False;
      { the next range may begin in the same run }
      if IsLtr and (EndOffset <= RunEnd) or IsRtl and (StartOffset >= RunStart) then
        Break;
    end;
    Inc(RunIndex);
  end;
  Result := RunIndex;
  if not HasGlyphs then
    Exit;
  if IsRtl and (Length(Target.FRuns) <> SizeBefore) then
    Target.ReorderRtlRuns(SizeBefore);
  Target.FHasVerticalOffsets := Target.FHasVerticalOffsets or FHasVerticalOffsets;
end;

{ begins empty and takes over one range }
function TShapeResult.SubRange(StartOffset, EndOffset: LongInt): TShapeResult;
begin
  Result := TShapeResult.Create(0, 0, FDirection);
  CopyRange(StartOffset, EndOffset, Result);
end;

function TShapeResult.CopyAdjustedOffset(NewStartIndex: LongInt): TShapeResult;
var Run: TShapeResultRun;
begin
  Result := TShapeResult.CreateCopy(Self);
  for Run in Result.FRuns do
    Inc(Run.FStartIndex, NewStartIndex - FStartIndex);
  Result.FStartIndex := NewStartIndex;
end;

{ the mark is one character, so the first glyph of all is the one }
function TShapeResult.EmphasisMarkGlyphData(const Description: TFontDescription; out Glyph: TGlyph;
  out FontData: TSimpleFontData; out Rotation: TCanvasRotationInVertical): Boolean;
var Run: TShapeResultRun;
begin
  Glyph := 0;
  FontData := nil;
  Rotation := kRegularRotation;
  for Run in FRuns do
    if Run.NumGlyphs > 0 then
    begin
      Glyph := Run.Glyphs[0].Glyph;
      FontData := Run.FFontData.EmphasisMarkFontData(Description);
      Rotation := Run.FRotation;
      Exit(True);
    end;
  Result := False;
end;

{ ------------------------------------------------ TShapeResultView --- }

class function TShapeResultSegment.Create(ASource: TShapeResultBase; AStart, AnEnd: LongInt): TShapeResultSegment;
begin
  Result.Source := ASource;
  Result.StartIndex := AStart;
  Result.EndIndex := AnEnd;
end;

{ From left to right FIndexOffset is where it begins in the text, and the parts count from there. From right to left it
  is FStartIndex, and they count from the beginning of the text }
constructor TShapeResultView.Create(const Segments: array of TShapeResultSegment);
var I: LongInt;
begin
  inherited Create;
  FDirection := Segments[0].Source.Direction;
  if IsLtr then
    FIndexOffset := Max(Segments[0].Source.StartIndex, Segments[0].StartIndex)
  else
    FStartIndex := Max(Segments[0].Source.StartIndex, Segments[0].StartIndex);
  { the parts are kept as they are seen, so the segments go in backwards from
    right to left }
  for I := 0 to High(Segments) do
  begin
    FHasVerticalOffsets := FHasVerticalOffsets or Segments[I].Source.HasVerticalOffsets;
    if IsLtr then
      Populate(Segments[I])
    else
      Populate(Segments[High(Segments) - I]);
  end;
end;

constructor TShapeResultView.Create(Source: TShapeResultBase);
begin
  Create([TShapeResultSegment.Create(Source)]);
end;

constructor TShapeResultView.Create(Source: TShapeResultBase; AStart, AnEnd: LongInt);
begin
  Create([TShapeResultSegment.Create(Source, AStart, AnEnd)]);
end;

procedure TShapeResultView.Trace(Visitor: TVisitor);
var I: LongInt;
begin
  for I := 0 to High(FParts) do
    Visitor.Trace(FParts[I].Run);
  inherited;
end;

function TShapeResultView.GetStartIndex: LongInt;
begin
  Result := FStartIndex + FIndexOffset;
end;

function TShapeResultView.PartCount: LongInt;
begin
  Result := Length(FParts);
end;

procedure TShapeResultView.GetPart(I: LongInt; out Part: TShapeResultPart);
begin
  Part := FParts[I];
end;

function TShapeResultView.ComputeInkBounds: TRectF;
begin
  if not FHasInkBounds then
  begin
    FInkBounds := inherited ComputeInkBounds;
    FHasInkBounds := True;
  end;
  Result := FInkBounds;
end;

{ adds what a segment shows of its source }
procedure TShapeResultView.Populate(const Segment: TShapeResultSegment);
var
  Source: TShapeResultBase;
  I, J, IndexDiff, PartStart, PartEnd, RunStart, RangeStart, RangeEnd, Count: LongInt;
  Part, NewPart: TShapeResultPart;
  Total: TInlineLayoutUnit;
begin
  Source := Segment.Source;
  I := Max(Segment.StartIndex, Source.StartIndex);
  { how far the characters move }
  IndexDiff := FStartIndex + FNumCharacters - I;
  Inc(FNumCharacters, Min(Segment.EndIndex, Source.EndIndex) - I);
  Count := Length(FParts);
  SetLength(FParts, Count + Source.PartCount);
  for I := 0 to Source.PartCount - 1 do
  begin
    Source.GetPart(I, Part);
    PartStart := Part.StartIndex + Source.FIndexOffset;
    if Source.IsRtl then
      PartStart := Max(PartStart, Part.Offset);
    PartEnd := PartStart + Part.NumCharacters;
    { the part is outside of the segment }
    if (Segment.EndIndex <= PartStart) or (Part.NumCharacters > 0) and (Segment.StartIndex >= PartEnd) then
      Continue;
    RunStart := PartStart - Part.Offset;
    { from here on both borders count within the run }
    RangeStart := 0;
    if Segment.StartIndex > RunStart then
      RangeStart := Max(Segment.StartIndex, PartStart) - RunStart;
    RangeEnd := Min(Segment.EndIndex, PartEnd) - RunStart;
    NewPart.Run := Part.Run;
    NewPart.NumCharacters := RangeEnd - RangeStart;
    NewPart.Offset := RangeStart;
    NewPart.StartIndex := RunStart + RangeStart + IndexDiff;
    { all of the part is wanted, so nothing has to be measured }
    if (PartStart >= Segment.StartIndex) and (PartEnd <= Segment.EndIndex) then
    begin
      NewPart.Range := Part.Range;
      NewPart.Width := Part.Width;
    end
    else
    { only some glyphs: find them and add up their widths }
    begin
      NewPart.Range := Part.Run.FindGlyphDataRange(Part.Range, RangeStart, RangeEnd);
      Total := 0;
      for J := NewPart.Range.Start to NewPart.Range.Start + NewPart.Range.Size - 1 do
        Inc(Total, Part.Run.Glyphs[J].Advance);
      NewPart.Width := InlineUnitToFloat(Total);
    end;
    FWidth := FWidth + NewPart.Width;
    FParts[Count] := NewPart;
    Inc(Count);
  end;
  SetLength(FParts, Count);
end;

{ a result of its own with copied glyphs, which can be changed }
function TShapeResultView.CreateShapeResult: TShapeResult;
var
  I, J: LongInt;
  Part: PShapeResultPart;
  Run: TShapeResultRun;
begin
  Result := TShapeResult.Create(StartIndex, FNumCharacters, FDirection);
  SetLength(Result.FRuns, Length(FParts));
  for I := 0 to High(FParts) do
  begin
    Part := @FParts[I];
    Run := TShapeResultRun.Create(Part.Run.FFontData, Part.Run.FDirection, Part.Run.FRotation, Part.Run.FScript,
      Part.StartIndex + FIndexOffset, Part.Range.Size, Part.NumCharacters);
    Run.CopyFromRange(Part.Run, Part.Range);
    { they count from the beginning of the part now }
    for J := 0 to Run.NumGlyphs - 1 do
      Run.Glyphs[J].CharacterIndex := Run.Glyphs[J].CharacterIndex - Part.Offset;
    Run.FWidth := Part.Width;
    Result.FRuns[I] := Run;
  end;
  Result.FHasVerticalOffsets := FHasVerticalOffsets;
  Result.FWidth := FWidth;
end;

{ as in TShapeResult, over the parts }
function TShapeResultView.PreviousSafeToBreakOffset(Index: LongInt): LongInt;
var I, RunStart: LongInt;
begin
  for I := High(FParts) downto 0 do
  begin
    RunStart := FParts[I].StartIndex + FIndexOffset;
    if Index >= RunStart then
    begin
      if Index - RunStart <= FParts[I].NumCharacters then
        Exit(FParts[I].PreviousSafeToBreakOffset(Index - RunStart) + RunStart);
      if IsLtr then
        Exit(RunStart + FParts[I].NumCharacters);
    end
    else if IsRtl then
    begin
      if I = High(FParts) then
        Exit(FParts[I].StartIndex);
      Exit(FParts[I + 1].StartIndex + FParts[I + 1].NumCharacters);
    end;
  end;
  Result := StartIndex;
end;

end.
