{ blink.harfbuzz_shaper - turns text into glyphs, and goes from font to font until
  every character has one. After Chromium 150's third_party/blink/renderer/
  platform/fonts/shaping/harfbuzz_shaper.cc, case_mapping_harfbuzz_buffer_filler
  .cc, shape_options.h and ../opentype/open_type_caps_support.cc. Copyright (c)
  2012 Google Inc., 2013 BlackBerry Limited, 2015-2024 The Chromium Authors;
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - Text without a character above U+00FF is one segment, and counts as Latin.
    The original does that if the string happens to have 8 bits.
  - Small capitals of fonts that only have Apple's tables (morx) are not known.
  - Whether a font has a feature is asked in a few lines of its own.
  - ReportNotDefGlyph is missing, with which Chromium counts the characters that
    no font has. }
unit blink.harfbuzz_shaper;

{$mode delphi}{$H+}{$pointermath on}{$Q-}{$R-}

interface

uses blink.text_direction, blink.font, blink.run_segmenter, blink.shape_result;

type
  { what of the text is at the end of a line, where punctuation has no room beside it }
  TShapeOptions = record
    IsLineStart, HanKerningStart, HanKerningEnd: Boolean;
    class function None: TShapeOptions; static;
  end;

  THarfBuzzShaper = record
  private
    FText: UnicodeString;
    FIsWide: Boolean;
  public
    { without IsWide, a text with only the letters of Latin-1 stands upright in vertical lines }
    class function Create(const Text: UnicodeString; IsWide: Boolean = False): THarfBuzzShaper; static;
    { the characters from Start to End_, counted from 0. What is around them may have an influence }
    function Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt): TShapeResult; overload;
    { Ranges are the segments, as TRunSegmenter gives them }
    function Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt; const Ranges: TRunSegmenterRanges;
      const Options: TShapeOptions): TShapeResult; overload;
    function Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt;
      const Ranges: TRunSegmenterRanges): TShapeResult; overload;
    function Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt; const Range: TRunSegmenterRange;
      const Options: TShapeOptions): TShapeResult; overload;
    function Shape(Font: TFont; Direction: TTextDirection): TShapeResult; overload;
    property Text: UnicodeString read FText;
  end;

implementation

uses base.strings.string_view, icu.uscript, icu.casemap, blink.string_functions, blink.layout_locale, blink.character,
  blink.font_description, blink.simple_font_data, blink.han_kerning, harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout,
  blink.font_metrics, harfbuzz.shaper, harfbuzz.shape, harfbuzz.tag;

class function TShapeOptions.None: TShapeOptions;
begin
  Result := Default(TShapeOptions);
end;

{ -------------------------------------------------- small capitals --- }

type
  TCaseMapIntend = (kKeepSameCase, kUpperCase, kLowerCase);

  { what to do for font-variant-caps with a font that may not have it }
  TCapsSupport = record
  private type
    { kFallback: it has others that are similar }
    TFontSupport = (kFull, kFallback, kNone);
    TSynthesis = (kNoSynthesis, kLowerToSmallCaps, kUpperToSmallCaps, kBothToSmallCaps);
  private
    FFace: THbFace;
    FRequested: TFontVariantCaps;
    FIsSynthesisAllowed: Boolean;
    FScript: THbScript;
    FSupport: TFontSupport;
    FSynthesis: TSynthesis;
    function Supports(const Feature: AnsiString): Boolean;
    procedure DetermineFontSupport;
  public
    class function Create(Face: THbFace; Requested: TFontVariantCaps; IsSynthesisAllowed: Boolean;
      Script: THbScript): TCapsSupport; static;
    { small letters and capitals have to be shaped by themselves }
    function NeedsRunCaseSplitting: Boolean;
    { capitals of a smaller font are taken }
    function NeedsSyntheticFont(RunCase: TSmallCapsBehavior): Boolean;
    function NeedsCaseChange(RunCase: TSmallCapsBehavior): TCaseMapIntend;
    function FontFeatureToUse(RunCase: TSmallCapsBehavior): TFontVariantCaps;
  end;

class function TCapsSupport.Create(Face: THbFace; Requested: TFontVariantCaps; IsSynthesisAllowed: Boolean;
  Script: THbScript): TCapsSupport;
begin
  Result.FFace := Face;
  Result.FRequested := Requested;
  Result.FIsSynthesisAllowed := IsSynthesisAllowed;
  Result.FScript := Script;
  Result.FSupport := kFull;
  Result.FSynthesis := kNoSynthesis;
  if Requested <> kCapsNormal then
    Result.DetermineFontSupport;
end;

function TCapsSupport.Supports(const Feature: AnsiString): Boolean;
var
  Table: THbLayoutTable;
  Scripts, Languages: TArray<THbTag>;
  Script, Index: LongInt;
  Chosen: THbTag;
begin
  Table := FFace.Gsub;
  if not Table.HasData then
    Exit(False);
  HbTagsFromScriptAndLanguage(FScript, '', Scripts, Languages);
  Table.SelectScript(Scripts, Script, Chosen);
  if Script <> kHbNotFound then
    for Index in Table.LanguageFeatures(Script, kHbNotFound) do
      if Table.FeatureTag(Index) = HbTag(Feature) then
        Exit(True);
  Result := False;
end;

procedure TCapsSupport.DetermineFontSupport;
begin
  case FRequested of
    kSmallCaps:
      if not Supports('smcp') then
      begin
        FSupport := kNone;
        FSynthesis := kLowerToSmallCaps;
      end;
    kAllSmallCaps:
      if not (Supports('smcp') and Supports('c2sc')) then
      begin
        FSupport := kNone;
        FSynthesis := kBothToSmallCaps;
      end;
    kPetiteCaps:
      if not Supports('pcap') then
        if Supports('smcp') then
          FSupport := kFallback
        else
        begin
          FSupport := kNone;
          FSynthesis := kLowerToSmallCaps;
        end;
    kAllPetiteCaps:
      if not (Supports('pcap') and Supports('c2pc')) then
        if Supports('smcp') and Supports('c2sc') then
          FSupport := kFallback
        else
        begin
          FSupport := kNone;
          FSynthesis := kBothToSmallCaps;
        end;
    kUnicase:
      if not Supports('unic') then
      begin
        FSynthesis := kUpperToSmallCaps;
        if Supports('smcp') then
          FSupport := kFallback
        else
          FSupport := kNone;
      end;
    kTitlingCaps:
      if not Supports('titl') then
        FSupport := kNone;
  end;
end;

function TCapsSupport.NeedsRunCaseSplitting: Boolean;
begin
  Result := (FSupport <> kFull) and (FRequested <> kTitlingCaps) and FIsSynthesisAllowed;
end;

function TCapsSupport.NeedsSyntheticFont(RunCase: TSmallCapsBehavior): Boolean;
begin
  Result := NeedsRunCaseSplitting and (FSupport = kNone) and
    ((RunCase = kSmallCapsUppercaseNeeded) and (FSynthesis in [kLowerToSmallCaps, kBothToSmallCaps]) or
    (RunCase = kSmallCapsSameCase) and (FSynthesis in [kUpperToSmallCaps, kBothToSmallCaps]));
end;

function TCapsSupport.NeedsCaseChange(RunCase: TSmallCapsBehavior): TCaseMapIntend;
begin
  Result := kKeepSameCase;
  if (FSupport = kFull) or not FIsSynthesisAllowed then
    Exit;
  if (RunCase = kSmallCapsSameCase) and (FSupport = kFallback) and
    (FSynthesis in [kBothToSmallCaps, kUpperToSmallCaps]) then
    Result := kLowerCase
  else if (RunCase = kSmallCapsUppercaseNeeded) and (FSupport = kNone) and
    (FSynthesis in [kLowerToSmallCaps, kBothToSmallCaps]) then
    Result := kUpperCase;
end;

function TCapsSupport.FontFeatureToUse(RunCase: TSmallCapsBehavior): TFontVariantCaps;
begin
  Result := kCapsNormal;
  if FSupport = kFull then
    Result := FRequested
  else if FSupport = kFallback then
    if FRequested = kAllPetiteCaps then
      Result := kAllSmallCaps
    else if (FRequested = kPetiteCaps) or (FRequested = kUnicase) and (RunCase = kSmallCapsSameCase) then
      Result := kSmallCaps;
end;

{ in the order in which HarfBuzz gets them }
function CapsFeatures(Caps: TFontVariantCaps): THbFeatures;
begin
  case Caps of
    kSmallCaps:
      Result := [HbFeature(HbTag('smcp'), 1)];
    kAllSmallCaps:
      Result := [HbFeature(HbTag('c2sc'), 1), HbFeature(HbTag('smcp'), 1)];
    kPetiteCaps:
      Result := [HbFeature(HbTag('pcap'), 1)];
    kAllPetiteCaps:
      Result := [HbFeature(HbTag('c2pc'), 1), HbFeature(HbTag('pcap'), 1)];
    kUnicase:
      Result := [HbFeature(HbTag('unic'), 1)];
    kTitlingCaps:
      Result := [HbFeature(HbTag('titl'), 1)];
  else
    Result := nil;
  end;
end;

procedure FillBuffer(Intend: TCaseMapIntend; const Locale: UnicodeString; Buffer: THarfBuzzBuffer;
  const Text: UnicodeString; Start, Count: LongInt);

  function Map(const S: TStringView16): UnicodeString;
  begin
    if Intend = kUpperCase then
      Result := CaseMapToUpper(UTF8Encode(Locale), S)
    else
      Result := CaseMapToLower(UTF8Encode(Locale), S);
  end;

var
  Mapped: UnicodeString;
  I, J: SizeInt;
  Place: LongInt;
begin
  if Intend = kKeepSameCase then
  begin
    Buffer.AddUtf16(PWideChar(Text), Length(Text), Start, Count);
    Exit;
  end;
  Mapped := Map(SV(Text));
  if Length(Mapped) = Length(Text) then
  begin
    Buffer.AddUtf16(PWideChar(Mapped), Length(Mapped), Start, Count);
    Exit;
  end;
  { One character has become several: they all count as the one. The first and the last call are for the context }
  Buffer.AddUtf16(PWideChar(Text), Length(Text), Start, 0);
  I := Start + 1;
  while I <= Start + Count do
  begin
    Place := I - 1;
    NextCodePoint(Text, I);
    Mapped := Map(SV(PWideChar(Text) + Place, I - 1 - Place));
    J := 1;
    while J <= Length(Mapped) do
      Buffer.Add(NextCodePoint(Mapped, J), Place);
  end;
  Buffer.AddUtf16(PWideChar(Text), Length(Text), Start + Count, 0);
end;

{ --------------------------------------------------------- shaping --- }

type
  { the second three are for text with a selector that no font so far knows; if none does, all begins again without }
  TFallbackStage = (kIntermediateStage, kLastStage, kIntermediateWithVS, kLastWithVS, kIntermediateIgnoreVS,
    kLastIgnoreVS);

  TQueueAction = (kQueueNextFont, kQueueRange, kQueueReset);

  TQueueItem = record
    Action: TQueueAction;
    Start, Count: LongInt;
    class function Create(AnAction: TQueueAction; AStart: LongInt = 0; ACount: LongInt = 0): TQueueItem; static;
  end;

  TBufferSlice = record
    StartCharacter, NumCharacters, StartGlyph, NumGlyphs: LongInt;
  end;

  { the work on one text. What a font has no glyph for is put in the queue behind it, for the next }
  TShaping = class
  private
    FText: UnicodeString;
    FFont: TFont;
    FDirection: TTextDirection;
    FStart, FEnd: LongInt;
    FOptions: TShapeOptions;
    FBuffer: THarfBuzzBuffer;
    FFeatures: THbFeatures;
    FQueue: TArray<TQueueItem>;
    { where it begins }
    FQueueStart: LongInt;
    FResult: TShapeResult;
    { for the piece in work }
    FStage: TFallbackStage;
    FIsFontQueued: Boolean;
    FItem: TQueueItem;
    FCurrentFont: TSimpleFontData;
    FScript: UScriptCode;
    FRotation: TCanvasRotationInVertical;
    procedure Push(const Item: TQueueItem);
    function QueueIsEmpty: Boolean; inline;
    function HarfBuzzDirection: THbDirection;
    function IsLastFontToShape: Boolean; inline;
    function ComputeSlice(OldGlyph, NewGlyph: LongInt): TBufferSlice;
    procedure QueueCharacters(const Slice: TBufferSlice);
    procedure CommitGlyphs(const Slice: TBufferSlice);
    procedure ExtractShapeResults;
    function CollectFallbackHintChars(NeedsAll: Boolean; out Hints: THintCharList): Boolean;
    procedure SplitUntilNextCaseChange(var Behavior: TSmallCapsBehavior);
    procedure ShapeRange(const Features: THbFeatures; Ranges: TFontDataForRangeSet; const Language: RawByteString);
  public
    constructor Create(const Text: UnicodeString; Font: TFont; Direction: TTextDirection; Start, End_: LongInt;
      const Options: TShapeOptions);
    destructor Destroy; override;
    procedure ShapeSegment(const Segment: TRunSegmenterRange);
    property ShapeResult: TShapeResult read FResult;
  end;

var
  { kept for the next time }
  Pool: THarfBuzzBuffer;

class function TQueueItem.Create(AnAction: TQueueAction; AStart, ACount: LongInt): TQueueItem;
begin
  Result.Action := AnAction;
  Result.Start := AStart;
  Result.Count := ACount;
end;

constructor TShaping.Create(const Text: UnicodeString; Font: TFont; Direction: TTextDirection; Start, End_: LongInt;
  const Options: TShapeOptions);
begin
  Assert((Start >= 0) and (Start <= End_) and (End_ <= Length(Text)));
  FText := Text;
  FFont := Font;
  FDirection := Direction;
  FStart := Start;
  FEnd := End_;
  FOptions := Options;
  FFeatures := Copy(Font.Features);
  FResult := TShapeResult.Create(Start, End_ - Start, Direction);
  FBuffer := Pool;
  Pool := nil;
  if FBuffer = nil then
    FBuffer := THarfBuzzBuffer.Create;
end;

destructor TShaping.Destroy;
begin
  if Pool = nil then
  begin
    FBuffer.Reset;
    Pool := FBuffer;
  end
  else
    FBuffer.Free;
  inherited;
end;

procedure TShaping.Push(const Item: TQueueItem);
begin
  Insert(Item, FQueue, Length(FQueue));
end;

function TShaping.QueueIsEmpty: Boolean;
begin
  Result := FQueueStart = Length(FQueue);
end;

function TShaping.HarfBuzzDirection: THbDirection;
begin
  if FFont.Description.IsVerticalAnyUpright and IsCanvasRotationInVerticalUpright(FRotation) then
    Result := kHbTtb
  else
    Result := kHbLtr;
  if FDirection = TTextDirection.kRtl then
    Result := HbReverse(Result);
end;

function TShaping.IsLastFontToShape: Boolean;
begin
  Result := FStage in [kLastStage, kLastIgnoreVS];
end;

function TShaping.ComputeSlice(OldGlyph, NewGlyph: LongInt): TBufferSlice;
var
  Info: PHbGlyphInfo;
  ShapeEnd: LongInt;
begin
  Info := FBuffer.Info;
  Result.StartGlyph := OldGlyph;
  Result.NumGlyphs := NewGlyph - OldGlyph;
  ShapeEnd := FItem.Start + FItem.Count;
  if ShapeEnd > FEnd then
    ShapeEnd := FEnd;
  if HbIsForward(FBuffer.Direction) then
  begin
    Result.StartCharacter := Info[OldGlyph].Cluster;
    if NewGlyph < FBuffer.Len then
      ShapeEnd := Info[NewGlyph].Cluster;
  end
  else
  begin
    Result.StartCharacter := Info[NewGlyph - 1].Cluster;
    if OldGlyph > 0 then
      ShapeEnd := Info[OldGlyph - 1].Cluster;
  end;
  Result.NumCharacters := ShapeEnd - Result.StartCharacter;
end;

procedure TShaping.QueueCharacters(const Slice: TBufferSlice);
begin
  if not FIsFontQueued then
  begin
    if FStage = kLastWithVS then
      Push(TQueueItem.Create(kQueueReset))
    else
      Push(TQueueItem.Create(kQueueNextFont));
    FIsFontQueued := True;
  end;
  Push(TQueueItem.Create(kQueueRange, Slice.StartCharacter, Slice.NumCharacters));
end;

procedure TShaping.CommitGlyphs(const Slice: TBufferSlice);
var
  Rest: TBufferSlice;
  Run: TShapeResultRun;
  Direction: THbDirection;
  RunStart, Next: LongInt;
begin
  Direction := HarfBuzzDirection;
  Rest := Slice;
  RunStart := Slice.StartCharacter;
  { more than one if a run would be too long }
  repeat
    Run := TShapeResultRun.Create(FCurrentFont, Direction, FRotation, HbScriptOf(FScript), RunStart, Rest.NumGlyphs,
      Rest.NumCharacters);
    FResult.InsertRun(Run, Rest.StartGlyph, Rest.NumGlyphs, Next, FBuffer);
    Dec(Rest.NumGlyphs, Next - Rest.StartGlyph);
    Rest.StartGlyph := Next;
    Inc(Rest.StartCharacter, Run.NumCharacters);
    Dec(Rest.NumCharacters, Run.NumCharacters);
    if HbIsForward(Direction) then
      RunStart := Rest.StartCharacter;
  until Rest.NumGlyphs = 0;
end;

{ Glyphs of clusters that are complete are kept, the others go to the next font, with all characters of the cluster }
procedure TShaping.ExtractShapeResults;
type
  TClusterResult = (kShaped, kNotDef, kUnknown);
var
  Current, Previous, GlyphResult: TClusterResult;
  I, LastChange, PreviousStart: LongInt;
  Glyph, Cluster, PreviousCluster: LongWord;

  procedure Finish(Old, New: LongInt; Kind: TClusterResult);
  begin
    if (Kind = kShaped) or IsLastFontToShape then
      CommitGlyphs(ComputeSlice(Old, New))
    else
      QueueCharacters(ComputeSlice(Old, New));
  end;

begin
  if FBuffer.Len = 0 then
    Exit;
  Current := kUnknown;
  Previous := kUnknown;
  Cluster := 0;
  LastChange := 0;
  PreviousStart := 0;
  for I := 0 to FBuffer.Len - 1 do
  begin
    Glyph := FBuffer.Info[I].Codepoint;
    PreviousCluster := Cluster;
    Cluster := FBuffer.Info[I].Cluster;
    GlyphResult := kShaped;
    if Glyph = 0 then
      GlyphResult := kNotDef
    else if Glyph = kUnmatchedVSGlyphId then
    begin
      if FStage = kIntermediateStage then
        FStage := kIntermediateWithVS
      else if FStage = kLastStage then
        FStage := kLastWithVS;
      GlyphResult := kNotDef;
    end
    { HarfBuzz takes a normal space for one that a font does not have }
    else if (Glyph = FCurrentFont.SpaceGlyph) and not IsLastFontToShape and
      (FText[Cluster + 1] = WideChar(kIdeographicSpaceCharacter)) then
      GlyphResult := kNotDef;
    if Cluster <> PreviousCluster then
    begin
      if (Previous <> Current) and (Previous <> kUnknown) then
      begin
        if (Current = kShaped) and not IsLastFontToShape then
          QueueCharacters(ComputeSlice(LastChange, PreviousStart))
        else
          CommitGlyphs(ComputeSlice(LastChange, PreviousStart));
        LastChange := PreviousStart;
      end;
      Previous := Current;
      PreviousStart := I;
      Current := GlyphResult;
    end
    else if (GlyphResult <> kShaped) or (Current = kNotDef) then
      Current := kNotDef
    else
      Current := kShaped;
  end;
  if (Current <> Previous) and (Previous <> kUnknown) and not IsLastFontToShape then
  begin
    Finish(LastChange, PreviousStart, Previous);
    Finish(PreviousStart, FBuffer.Len, Current);
  end
  else
    Finish(LastChange, FBuffer.Len, Current);
end;

{ the characters that wait for the font }
function TShaping.CollectFallbackHintChars(NeedsAll: Boolean; out Hints: THintCharList): Boolean;
var
  I, Count, C: LongInt;
  Iterator: TUtf16TextIterator;
begin
  Hints := nil;
  Count := 0;
  I := FQueueStart;
  while (I < Length(FQueue)) and (FQueue[I].Action <> kQueueNextFont) do
  begin
    Iterator := TUtf16TextIterator.Create(SV(PWideChar(FText) + FQueue[I].Start, FQueue[I].Count));
    while Iterator.Consume(C) do
    begin
      if Count = Length(Hints) then
        SetLength(Hints, Count * 2 + 4);
      Hints[Count] := C;
      Inc(Count);
      if not NeedsAll and not IsCommonOrInheritedScript(C) then
      begin
        SetLength(Hints, Count);
        Exit(True);
      end;
      Iterator.Advance;
    end;
    Inc(I);
  end;
  SetLength(Hints, Count);
  Result := Count > 0;
end;

procedure TShaping.SplitUntilNextCaseChange(var Behavior: TSmallCapsBehavior);
var
  Iterator: TSmallCapsIterator;
  Limit: LongInt;
begin
  Iterator := TSmallCapsIterator.Create(SV(PWideChar(FText) + FItem.Start, FItem.Count));
  if not Iterator.Consume(Limit, Behavior) then
    Exit;
  if (Limit > 0) and (Limit < FItem.Count) then
  begin
    { in the place that FItem had }
    Dec(FQueueStart);
    FQueue[FQueueStart] := TQueueItem.Create(kQueueRange, FItem.Start + Limit, FItem.Count - Limit);
    FItem.Count := Limit;
  end;
end;

{ to a whole number of 65536ths }
procedure RoundPosition(var Value: LongInt);
begin
  if Value and $FFFF <> 0 then
    Value := LRoundF(Single(Value) / 65536) * 65536;
end;

procedure TShaping.ShapeRange(const Features: THbFeatures; Ranges: TFontDataForRangeSet;
  const Language: RawByteString);
var
  All: THbFeatures;
  Resolved: TResolvedFontFeatures;
  I: LongInt;
  Direction: THbDirection;
begin
  All := Features;
  Resolved := FCurrentFont.PlatformData.ResolvedFeatures;
  if Resolved <> nil then
  begin
    All := nil;
    SetLength(All, Length(Resolved));
    for I := 0 to High(Resolved) do
      All[I] := HbFeature(Resolved[I].Tag, Resolved[I].Value);
    All := Concat(All, Features);
  end;
  Direction := HarfBuzzDirection;
  FBuffer.Language := Language;
  FBuffer.Script := HbScriptOf(FScript);
  FBuffer.Direction := Direction;
  HbShape(FCurrentFont.PlatformData.GetHarfBuzzFace.GetScaledFont(Ranges.Ranges, HbIsVertical(Direction),
    FFont.Description.SpecifiedSize), FBuffer, All);
  if FCurrentFont.SkFont.IsOnWholePixels then
    for I := 0 to FBuffer.Len - 1 do
    begin
      RoundPosition(FBuffer.Pos[I].XOffset);
      RoundPosition(FBuffer.Pos[I].YOffset);
      RoundPosition(FBuffer.Pos[I].XAdvance);
      RoundPosition(FBuffer.Pos[I].YAdvance);
    end;
end;

function CanvasRotationForRun(Orientation: TFontOrientation; Render: TRenderOrientation;
  IsOblique: Boolean): TCanvasRotationInVertical;
begin
  Result := kRegularRotation;
  if (Orientation = kFontVerticalUpright) or (Orientation = kFontVerticalMixed) and (Render = kOrientationKeep) then
    if IsOblique then
      Result := kRotateCanvasUprightOblique
    else
      Result := kRotateCanvasUpright
  else if (Orientation = kFontVerticalMixed) and IsOblique then
    Result := kObliqueRotation;
end;

function LanguageOf(const Description: TFontDescription): RawByteString;
var
  Name: RawByteString;
  I: LongInt;
begin
  { it is the name of an OpenType language }
  if not Description.LanguageOverride.IsEmpty then
  begin
    Name := Copy(UTF8Encode(Description.LanguageOverride.Text), 1, 4);
    while Length(Name) < 4 do
      Name := Name + ' ';
    if (Name <> 'dflt') and (Name <> 'DFLT') then
    begin
      Result := 'x-hbot-';
      for I := 1 to 4 do
        Result := Result + HexStr(Ord(Name[I]), 2);
      Exit(HbLanguage(Result));
    end;
  end;
  Result := Description.LocaleOrDefault.HarfbuzzLanguage;
end;

procedure TShaping.ShapeSegment(const Segment: TRunSegmenterRange);
var
  Description: PFontDescription;
  Locale: TLayoutLocale;
  Language: RawByteString;
  Caps: TCapsSupport;
  NeedsCaps, IsHanKerning: Boolean;
  HanKerning: THanKerning;
  HanOptions: THanKerningOptions;
  Priority: TFontFallbackPriority;
  Iterator: TFontFallbackIterator;
  Hints: THintCharList;
  Candidate: TFontDataForRangeSet;
  CaseBehavior: TSmallCapsBehavior;
  Intend: TCaseMapIntend;
  ShapeStart, ShapeEnd: LongInt;
  Features: THbFeatures;
begin
  Description := FFont.Description;
  Locale := Description.LocaleOrDefault;
  Language := LanguageOf(Description^);
  NeedsCaps := Description.VariantCaps <> kCapsNormal;
  HanKerning := THanKerning.Create(FText, Segment.Start, Segment.End_, Description^);
  Priority := Segment.Priority;
  if not HasVSFallbackPriority(Priority) then
    if Description.VariantEmoji = kEmojiVariantEmoji then
      Priority := kPriorityEmojiEmoji
    else if Description.VariantEmoji = kTextVariantEmoji then
      Priority := kPriorityText;
  Iterator := FFont.CreateFallbackIterator(Priority);
  FQueue := nil;
  FQueueStart := 0;
  Push(TQueueItem.Create(kQueueNextFont));
  Push(TQueueItem.Create(kQueueRange, Segment.Start, Segment.End_ - Segment.Start));
  FIsFontQueued := False;
  FScript := Segment.Script;
  FStage := kIntermediateStage;
  Candidate := nil;
  VariationSelectorMode := GetVariationSelectorModeFromFontVariantEmoji(Description.VariantEmoji);

  while not QueueIsEmpty do
  begin
    FItem := FQueue[FQueueStart];
    Inc(FQueueStart);
    if FItem.Action <> kQueueRange then
    begin
      if FItem.Action = kQueueReset then
      begin
        Iterator.Reset;
        FStage := kIntermediateIgnoreVS;
        VariationSelectorMode := kIgnoreVariationSelector;
      end;
      { it may be that nothing is left over }
      if not CollectFallbackHintChars(Iterator.NeedsHintList, Hints) then
        Break;
      Candidate := Iterator.Next(Hints);
      if (Candidate = nil) or (Candidate.FontData = nil) then
        Break;
      FIsFontQueued := False;
      Continue;
    end;
    if not Iterator.HasNext then
      case FStage of
        kIntermediateStage: FStage := kLastStage;
        kIntermediateWithVS: FStage := kLastWithVS;
        kIntermediateIgnoreVS: FStage := kLastIgnoreVS;
      end;

    FCurrentFont := Candidate.FontData;
    CaseBehavior := kSmallCapsSameCase;
    if NeedsCaps then
    begin
      Caps := TCapsSupport.Create(FCurrentFont.PlatformData.GetHarfBuzzFace.Face, Description.VariantCaps,
        Description.SyntheticSmallCapsAllowed, HbScriptOf(FScript));
      if Caps.NeedsRunCaseSplitting then
        SplitUntilNextCaseChange(CaseBehavior);
    end;
    { the segment may be longer than what is wanted }
    ShapeStart := FItem.Start;
    if ShapeStart < FStart then
      ShapeStart := FStart;
    ShapeEnd := FItem.Start + FItem.Count;
    if ShapeEnd > FEnd then
      ShapeEnd := FEnd;
    if ShapeStart >= ShapeEnd then
      Continue;

    Intend := kKeepSameCase;
    Features := FFeatures;
    if NeedsCaps then
    begin
      Intend := Caps.NeedsCaseChange(CaseBehavior);
      if Caps.NeedsSyntheticFont(CaseBehavior) then
        FCurrentFont := FCurrentFont.SmallCapsFontData(Description^);
      Features := Concat(CapsFeatures(Caps.FontFeatureToUse(CaseBehavior)), FFeatures);
    end;
    FillBuffer(Intend, Locale.LocaleString.Text, FBuffer, FText, ShapeStart, ShapeEnd - ShapeStart);
    FRotation := CanvasRotationForRun(FCurrentFont.PlatformData.Orientation, Segment.RenderOrientation,
      Description.SyntheticOblique);
    IsHanKerning := False;
    if HanKerning.MayApply then
    begin
      HanOptions.IsHorizontal := HbIsHorizontal(HarfBuzzDirection);
      HanOptions.IsLineStart := FOptions.IsLineStart and (FStart = ShapeStart);
      HanOptions.ApplyStart := FOptions.HanKerningStart and (FStart = ShapeStart);
      HanOptions.ApplyEnd := FOptions.HanKerningEnd and (FEnd = ShapeEnd);
      Features := Copy(Features);
      IsHanKerning := HanKerning.AppendFontFeatures(FText, ShapeStart, ShapeEnd, FCurrentFont, Locale, HanOptions,
        Features);
    end;
    ShapeRange(Features, Candidate, Language);
    ExtractShapeResults;
    if IsHanKerning then
    begin
      FResult.AddUnsafeToBreak(HanKerning.UnsafeToBreakBefore);
      HanKerning.UnsafeToBreakBefore := nil;
      if not QueueIsEmpty then
        HanKerning.PrepareFallback(FText);
    end;
    FBuffer.Reset;
  end;
  VariationSelectorMode := kUseSpecifiedVariationSelector;
end;

{ ------------------------------------------------- THarfBuzzShaper --- }

class function THarfBuzzShaper.Create(const Text: UnicodeString; IsWide: Boolean): THarfBuzzShaper;
begin
  Result.FIsWide := IsWide;
  Result.FText := Text;
end;

function THarfBuzzShaper.Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt): TShapeResult;
var
  Shaping: TShaping;
  Segmenter: TRunSegmenter;
  Range: TRunSegmenterRange;
begin
  if not FIsWide and IsLatin1Text(SV(FText)) then
    Exit(Shape(Font, Direction, Start, End_, TRunSegmenterRange.Create(Start, End_, USCRIPT_LATIN),
      TShapeOptions.None));
  Shaping := TShaping.Create(FText, Font, Direction, Start, End_, TShapeOptions.None);
  try
    Segmenter := TRunSegmenter.Create(SV(FText), Font.Description.Orientation);
    while Segmenter.Consume(Range) do
    begin
      if (Start < Range.End_) and (End_ > Range.Start) then
        Shaping.ShapeSegment(Range);
      if Range.End_ >= End_ then
        Break;
    end;
    Result := Shaping.ShapeResult;
  finally
    Shaping.Free;
  end;
end;

function THarfBuzzShaper.Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt;
  const Ranges: TRunSegmenterRanges; const Options: TShapeOptions): TShapeResult;
var
  Shaping: TShaping;
  I: LongInt;
begin
  Shaping := TShaping.Create(FText, Font, Direction, Start, End_, Options);
  try
    for I := 0 to High(Ranges) do
      Shaping.ShapeSegment(Ranges[I]);
    Result := Shaping.ShapeResult;
  finally
    Shaping.Free;
  end;
end;

function THarfBuzzShaper.Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt;
  const Ranges: TRunSegmenterRanges): TShapeResult;
begin
  Result := Shape(Font, Direction, Start, End_, Ranges, TShapeOptions.None);
end;

function THarfBuzzShaper.Shape(Font: TFont; Direction: TTextDirection; Start, End_: LongInt;
  const Range: TRunSegmenterRange; const Options: TShapeOptions): TShapeResult;
var Ranges: TRunSegmenterRanges;
begin
  Ranges := [Range];
  Result := Shape(Font, Direction, Start, End_, Ranges, Options);
end;

function THarfBuzzShaper.Shape(Font: TFont; Direction: TTextDirection): TShapeResult;
begin
  Result := Shape(Font, Direction, 0, Length(FText));
end;

finalization
  Pool.Free;
end.
