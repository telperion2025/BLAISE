{ harfbuzz.shape - turns a text of one script, direction and font into glyphs and
  where they go. After HarfBuzz d639197ed529's src/hb-ot-shape.cc and
  hb-shape.cc, which Chromium 150 has. Copyright 2009-2012 Red Hat, Inc., Google,
  Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. MIT licence,
  see licences/harfbuzz.txt.

  What is different here:
  - Fonts that only have Apple's tables for this (morx, kerx, trak) are shaped
    without them. }
unit harfbuzz.shape;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.shaper;

{ Afterwards the characters in Buffer are glyphs, each with the number of the
  character that it came from. The properties of Buffer must have been set }
procedure HbShape(Font: THbFont; Buffer: THarfBuzzBuffer; const Features: THbFeatures = nil);
{ the same with a plan for the face of the font and these properties and features }
procedure HbShapeWithPlan(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer; const Features: THbFeatures);

implementation

uses icu.uchar, harfbuzz.apply, harfbuzz.normalize, harfbuzz.fallback, harfbuzz.kern;

{ what counts as letters when looking for numbers }
const
  kLetters = [TCharCategory.LowercaseLetter, TCharCategory.ModifierLetter, TCharCategory.OtherLetter,
    TCharCategory.TitlecaseLetter, TCharCategory.UppercaseLetter];
  { shown where a mark has nothing to stand on }
  kDottedCircle = $25CC;
  kFractionSlash = $2044;

{ letters that make flags in pairs }
function IsRegionalIndicator(C: LongWord): Boolean; inline;
begin
  Result := (C >= $1F1E6) and (C <= $1F1FF);
end;

{ as an enumeration }
function CategoryOf(const Info: THbGlyphInfo): TCharCategory; inline;
begin
  Result := TCharCategory(Info.Category);
end;

{ and which characters go on with the one before them, besides marks }
procedure SetUnicodeProps(Buffer: THarfBuzzBuffer);
var I: LongInt; C: LongWord; Category: TCharCategory; Info: PHbGlyphInfo;
begin
  Info := Buffer.Info;
  I := 0;
  while I < Buffer.Len do
  begin
    { its category and class }
    Buffer.SetUnicodeProps(Info[I]);
    C := Info[I].Codepoint;
    { there are no marks below this }
    if C >= $80 then
    begin
      Category := CategoryOf(Info[I]);
      { most letters need nothing more }
      if Category in [TCharCategory.LowercaseLetter, TCharCategory.UppercaseLetter, TCharCategory.TitlecaseLetter,
        TCharCategory.OtherLetter, TCharCategory.SpaceSeparator] then
      { a colour of skin belongs to the one before it }
      else if (Category = TCharCategory.ModifierSymbol) and (C >= $1F3FB) and (C <= $1F3FF) then
        Buffer.SetContinuation(Info[I])
      else if (I > 0) and IsRegionalIndicator(C) then
      begin
        { two of them are a flag }
        if IsRegionalIndicator(Info[I - 1].Codepoint) and not Info[I - 1].IsContinuation then
          Buffer.SetContinuation(Info[I]);
      end
      { a joiner belongs to the one before it, and a picture after it as well }
      else if Info[I].IsZwj then
      begin
        Buffer.SetContinuation(Info[I]);
        if (I + 1 < Buffer.Len) and
          u_hasBinaryProperty(Info[I + 1].Codepoint, TBinaryProperty.ExtendedPictographic) then
        begin
          Inc(I);
          Buffer.SetUnicodeProps(Info[I]);
          Buffer.SetContinuation(Info[I]);
        end;
      end
      { voiced sound marks of half width, and the tags of a flag }
      else if (C = $FF9E) or (C = $FF9F) or ((C >= $E0020) and (C <= $E007F)) then Buffer.SetContinuation(Info[I])
      else if C = kFractionSlash then Include(Buffer.Scratch, kHbHasFractionSlash);
    end;
    Inc(I);
  end;
end;

{ a mark at the start of a text has nothing to stand on }
procedure InsertDottedCircle(Buffer: THarfBuzzBuffer; Font: THbFont);
var Circle: THbGlyphInfo;
begin
  { only where the text really begins, and if the font has the circle }
  if (kHbDoNotInsertDottedCircle in Buffer.Flags) or not (kHbBeginningOfText in Buffer.Flags) or
    (Buffer.ContextLen[0] > 0) or not Buffer.Info[0].IsUnicodeMark or not Font.HasGlyph(kDottedCircle) then Exit;
  Circle := Default(THbGlyphInfo);
  Circle.Codepoint := kDottedCircle;
  Buffer.SetUnicodeProps(Circle);
  Buffer.ClearOutput;
  Buffer.Idx := 0;
  { it belongs to the same character as the mark }
  Circle.Cluster := Buffer.Cur[0].Cluster;
  Circle.Mask := Buffer.Cur[0].Mask;
  Buffer.OutputInfo(Circle);
  Buffer.Sync;
end;

procedure FormClusters(Buffer: THarfBuzzBuffer);
var Start, End_: LongInt;
begin
  { no character goes on with another }
  if not (kHbHasContinuations in Buffer.Scratch) then Exit;
  Start := 0;
  while Start < Buffer.Len do
  begin
    { a letter and all that goes with it is one cluster }
    End_ := Buffer.GraphemeEnd(Start);
    Buffer.MergeGraphemeClusters(Start, End_);
    Start := End_;
  end;
end;

{ Fonts have rules for the direction that a script is written in. In the other one the text is turned round }
procedure EnsureNativeDirection(Buffer: THarfBuzzBuffer);
var Direction, Native: THbDirection; I: LongInt; FoundNumber, FoundLetter: Boolean;
begin
  Direction := Buffer.Direction;
  Native := HbHorizontalDirection(Buffer.Script);
  { numbers go from left to right in every script }
  if (Native = kHbRtl) and (Direction = kHbLtr) then
  begin
    FoundNumber := False;
    FoundLetter := False;
    { looks for letters and digits }
    for I := 0 to Buffer.Len - 1 do
      if CategoryOf(Buffer.Info[I]) in kLetters then
      begin
        { one letter is enough }
        FoundLetter := True;
        Break;
      end
      else if (CategoryOf(Buffer.Info[I]) = TCharCategory.DecimalDigitNumber) or
        IsRegionalIndicator(Buffer.Info[I].Codepoint) then FoundNumber := True;
    { only numbers, so they stay as they are }
    if FoundNumber and not FoundLetter then Native := kHbLtr;
  end;
  { the font has no rules for this direction }
  if (HbIsHorizontal(Direction) and (Direction <> Native) and (Native <> kHbInvalidDirection)) or
    (HbIsVertical(Direction) and (Direction <> kHbTtb)) then
  begin
    { a letter and its marks stay in their order }
    Buffer.ReverseGroups(HbGraphemeGroup, Buffer.ClusterLevel = kHbMonotoneCharacters);
    Buffer.Direction := HbReverse(Direction);
  end;
end;

{ brackets for text from right to left, and signs for vertical text }
procedure RotateChars(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer; Target: THbDirection);
var I: LongInt; C: LongWord;
begin
  if HbIsBackward(Target) then
    for I := 0 to Buffer.Len - 1 do
    begin
      C := u_charMirror(Buffer.Info[I].Codepoint);
      { an open bracket looks like a closed one now }
      if (C <> Buffer.Info[I].Codepoint) and Font.HasGlyph(C) then Buffer.Info[I].Codepoint := C
      { the font has its own way to do that }
      else Buffer.Info[I].Mask := Buffer.Info[I].Mask or Plan.RtlmMask;
    end;
  if HbIsVertical(Target) and not Plan.HasVert then
    for I := 0 to Buffer.Len - 1 do
    begin
      C := VerticalCharFor(Buffer.Info[I].Codepoint);
      if (C <> Buffer.Info[I].Codepoint) and Font.HasGlyph(C) then Buffer.Info[I].Codepoint := C;
    end;
end;

{ digits around a fraction slash }
procedure SetupFractionMasks(Plan: THbShapePlan; Buffer: THarfBuzzBuffer);
var Before, After, Swap: LongWord; I, J, Start, End_: LongInt;
begin
  { there is no fraction, or the font can't do it }
  if not (kHbHasFractionSlash in Buffer.Scratch) or not Plan.HasFrac then Exit;
  Before := Plan.NumrMask or Plan.FracMask;
  After := Plan.FracMask or Plan.DnomMask;
  { the text is turned round, so what is before comes after }
  if not HbIsForward(Buffer.Direction) then
  begin
    Swap := Before;
    Before := After;
    After := Swap;
  end;
  I := 0;
  while I < Buffer.Len do
  begin
    { only a fraction slash makes a fraction }
    if Buffer.Info[I].Codepoint = kFractionSlash then
    begin
      Start := I;
      { the digits on both sides of it }
      End_ := I + 1;
      { all digits on both sides }
      while (Start > 0) and (CategoryOf(Buffer.Info[Start - 1]) = TCharCategory.DecimalDigitNumber) do Dec(Start);
      while (End_ < Buffer.Len) and (CategoryOf(Buffer.Info[End_]) = TCharCategory.DecimalDigitNumber) do Inc(End_);
      { without digits on both sides it is no fraction }
      if (Start = I) or (End_ = I + 1) then
      begin
        if Start = I then Buffer.UnsafeToConcat(Start, Start + 1);
        if End_ = I + 1 then Buffer.UnsafeToConcat(End_ - 1, End_);
      end
      { is there a number on both sides }
      else begin
        Buffer.UnsafeToBreak(Start, End_);
        { above the line, the slash, and below the line }
        for J := Start to I - 1 do Buffer.Info[J].Mask := Buffer.Info[J].Mask or Before;
        Buffer.Info[I].Mask := Buffer.Info[I].Mask or Plan.FracMask;
        for J := I + 1 to End_ - 1 do Buffer.Info[J].Mask := Buffer.Info[J].Mask or After;
        I := End_ - 1;
      end;
    end;
    Inc(I);
  end;
end;

{ which features are on for which character }
procedure SetupMasks(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer; const Features: THbFeatures);
var I: LongInt;
begin
  { first what the script wants }
  SetupFractionMasks(Plan, Buffer);
  Plan.Shaper.SetupMasks(Buffer, Font);
  for I := 0 to High(Features) do
    { then what the caller asks for in a part of the text }
    with Features[I] do
      { those for all of the text are in the plan already }
      if not HbIsGlobal(Features[I]) then
        Buffer.SetMasks(Value shl Plan.Map.ShiftOf(Tag), Plan.Map.MaskOf(Tag), From, To_);
end;

procedure SynthesizeGlyphClasses(Buffer: THarfBuzzBuffer);
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do
    { all but marks that can be seen }
    if (CategoryOf(Buffer.Info[I]) <> TCharCategory.NonSpacingMark) or Buffer.Info[I].IsDefaultIgnorable then
      Buffer.Info[I].GlyphProps := kHbBaseGlyph
    else Buffer.Info[I].GlyphProps := kHbMark;
end;

procedure Substitute(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer; const Features: THbFeatures;
  Target: THbDirection);
var I: LongInt;
begin
  { characters first, as long as they can still be told apart }
  RotateChars(Plan, Font, Buffer, Target);
  HbNormalize(Plan.Shaper, Buffer, Font);
  SetupMasks(Plan, Font, Buffer, Features);
  { the font doesn't say where the marks go }
  if Plan.FallbackMarkPositioning then HbFallbackRecategorizeMarks(Buffer);
  { from here on they are glyphs }
  for I := 0 to Buffer.Len - 1 do Buffer.Info[I].Codepoint := Buffer.Info[I].NormalizerGlyph;
  Buffer.ContentType := kHbGlyphs;
  HbSubstituteStart(Font, Buffer);
  if Plan.FallbackGlyphClasses then SynthesizeGlyphClasses(Buffer);
  Buffer.UpdateDigest;
  { what the font does with the glyphs }
  Plan.Map.Apply(kHbGsub, Font, Buffer);
end;

procedure ZeroMarkWidths(Buffer: THarfBuzzBuffer; AdjustOffsets: Boolean);
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do
    if Buffer.Info[I].IsMark then
      with Buffer.Pos[I] do
      begin
        { it is moved back by the width that it loses }
        if AdjustOffsets then
        begin
          Dec(XOffset, XAdvance);
          Dec(YOffset, YAdvance);
        end;
        XAdvance := 0;
        YAdvance := 0;
      end;
end;

{ invisible characters take no place }
procedure ZeroWidthDefaultIgnorables(Buffer: THarfBuzzBuffer);
var I: LongInt;
begin
  { there are none, or the caller wants to see them or takes them out }
  if not (kHbHasDefaultIgnorables in Buffer.Scratch) or
    (Buffer.Flags * [kHbPreserveDefaultIgnorables, kHbRemoveDefaultIgnorables] <> []) then Exit;
  for I := 0 to Buffer.Len - 1 do
    if Buffer.Info[I].IsDefaultIgnorable then
    begin
      Buffer.Pos[I].XAdvance := 0;
      Buffer.Pos[I].YAdvance := 0;
      if HbIsHorizontal(Buffer.Direction) then Buffer.Pos[I].XOffset := 0 else Buffer.Pos[I].YOffset := 0;
    end;
end;

{ the last large step: where all glyphs go }
procedure Position(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer);
var I, X, Y: LongInt; AdjustOffsets: Boolean; Kern: THbKern;
begin
  Buffer.ClearPositions;
  { as wide as the font says }
  if HbIsHorizontal(Buffer.Direction) then
    for I := 0 to Buffer.Len - 1 do Buffer.Pos[I].XAdvance := Font.GlyphHAdvance(Buffer.Info[I].Codepoint)
  else
    for I := 0 to Buffer.Len - 1 do
    begin
      { in columns, from another origin }
      Buffer.Pos[I].YAdvance := Font.GlyphVAdvance(Buffer.Info[I].Codepoint);
      if Font.GlyphVOrigin(Buffer.Info[I].Codepoint, X, Y) then
      begin
        Dec(Buffer.Pos[I].XOffset, X);
        Dec(Buffer.Pos[I].YOffset, Y);
      end;
    end;
  if kHbHasSpaceFallback in Buffer.Scratch then HbFallbackSpaces(Font, Buffer);

  { marks go back over the letter only where text goes forward }
  AdjustOffsets := Plan.AdjustMarkPositioningWhenZeroing and HbIsForward(Buffer.Direction);
  { with each shaper at another time: before the font moves them, or after }
  HbPositionStart(Buffer);
  if Plan.ZeroMarks and (Plan.Shaper.ZeroWidthMarks = kHbZeroWidthEarly) then ZeroMarkWidths(Buffer, AdjustOffsets);
  { where the font moves them }
  if Plan.ApplyGpos then Plan.Map.Apply(kHbGpos, Font, Buffer);
  if Plan.ApplyKern then
  begin
    Kern := THbKern.Create(Font.Face);
    Kern.Apply(Font, Buffer, Plan.KernMask);
    Kern.Free;
  end;
  if Plan.ZeroMarks and (Plan.Shaper.ZeroWidthMarks = kHbZeroWidthLate) then ZeroMarkWidths(Buffer, AdjustOffsets);
  ZeroWidthDefaultIgnorables(Buffer);
  HbPositionFinishOffsets(Buffer);
  { the font has said nothing about marks }
  if Plan.FallbackMarkPositioning then HbFallbackMarkPosition(Plan, Font, Buffer, AdjustOffsets);
  { back to how it is seen }
  if HbIsBackward(Buffer.Direction) then Buffer.Reverse;
end;

procedure DealWithVariationSelectors(Buffer: THarfBuzzBuffer);
var I: LongInt; P: PHbGlyphPosition;
begin
  { there is none, or it is to stay as it is }
  if not (kHbHasVariationSelectorFallback in Buffer.Scratch) or (Buffer.NotFoundVariationSelector = $FFFFFFFF) then
    Exit;
  { shown as the glyph that the caller chose }
  for I := 0 to Buffer.Len - 1 do
    if Buffer.Info[I].IsVariationSelector then
    begin
      Buffer.Info[I].Codepoint := Buffer.NotFoundVariationSelector;
      P := @Buffer.Pos[I];
      P.XAdvance := 0;
      P.YAdvance := 0;
      P.XOffset := 0;
      P.YOffset := 0;
      Buffer.Info[I].SetVariationSelector(False);
    end;
end;

{ for the function that takes them out }
function IsIgnorableGlyph(const Info: THbGlyphInfo): Boolean;
begin
  Result := Info.IsDefaultIgnorable;
end;

{ a glyph that isn't seen, or nothing at all }
procedure HideDefaultIgnorables(Buffer: THarfBuzzBuffer; Font: THbFont);
var I: LongInt; Invisible: LongWord;
begin
  if not (kHbHasDefaultIgnorables in Buffer.Scratch) or (kHbPreserveDefaultIgnorables in Buffer.Flags) then Exit;
  Invisible := Buffer.Invisible;
  { a space without a width, or nothing at all }
  if not (kHbRemoveDefaultIgnorables in Buffer.Flags) and
    ((Invisible <> 0) or Font.NominalGlyph(32, Invisible)) then
  begin
    for I := 0 to Buffer.Len - 1 do
      if Buffer.Info[I].IsDefaultIgnorable then Buffer.Info[I].Codepoint := Invisible;
  end
  else Buffer.DeleteGlyphsInPlace(IsIgnorableGlyph);
end;

{ all glyphs of a cluster have the same flags }
procedure PropagateFlags(Buffer: THarfBuzzBuffer);
var Start, End_, I: LongInt; Keep, Mask: LongWord; Tatweel: Boolean;
begin
  { only what the caller has asked for }
  Keep := kHbGlyphFlagsDefined;
  if not (kHbProduceUnsafeToConcat in Buffer.Flags) then Keep := Keep and not kHbUnsafeToConcat;
  Tatweel := kHbProduceSafeToInsertTatweel in Buffer.Flags;
  Start := 0;
  while Start < Buffer.Len do
  begin
    End_ := Buffer.ClusterEnd(Start);
    Mask := 0;
    { a flag of one is a flag of all }
    for I := Start to End_ - 1 do Mask := Mask or Buffer.Info[I].Mask;
    if Tatweel then
    begin
      { no line can end there, so nothing can be put in between }
      if Mask and kHbUnsafeToBreak <> 0 then Mask := Mask and not kHbSafeToInsertTatweel;
      if Mask and kHbSafeToInsertTatweel <> 0 then Mask := Mask or kHbUnsafeToBreak or kHbUnsafeToConcat;
    end;
    { all glyphs of a cluster have the same flags }
    for I := Start to End_ - 1 do Buffer.Info[I].Mask := Mask and Keep;
    Start := End_;
  end;
end;

{ all steps for one text }
procedure HbShapeWithPlan(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer; const Features: THbFeatures);
var Target: THbDirection;
begin
  { nothing to do }
  if Buffer.Len = 0 then Exit;
  { limits for this text }
  Buffer.Enter;
  { the text may be turned round, but in the end it is as it was }
  Target := Buffer.Direction;
  Buffer.ResetMasks(Plan.Map.GlobalMask);
  SetUnicodeProps(Buffer);
  InsertDottedCircle(Buffer, Font);
  FormClusters(Buffer);
  EnsureNativeDirection(Buffer);
  { the shaper for the script may change the characters first }
  Plan.Shaper.PreprocessText(Buffer, Font);
  { characters become glyphs }
  Substitute(Plan, Font, Buffer, Features, Target);
  { and get their places }
  Position(Plan, Font, Buffer);
  DealWithVariationSelectors(Buffer);
  HideDefaultIgnorables(Buffer, Font);
  Plan.Shaper.PostprocessGlyphs(Buffer, Font);
  PropagateFlags(Buffer);
  { the direction that the caller asked for }
  Buffer.Direction := Target;
  Buffer.Leave;
end;

{ looks for a plan that was made before }
procedure HbShape(Font: THbFont; Buffer: THarfBuzzBuffer; const Features: THbFeatures);
{ more than these are not kept }
const kMaxPlans = 16;
var Face: THbFace; Plan: TObject; Properties: THbSegmentProperties; I: LongInt;
begin
  { a plan depends on these, on the font, and on the features }
  Properties.Direction := Buffer.Direction;
  Properties.Script := Buffer.Script;
  Properties.Language := Buffer.Language;
  Face := Font.Face;
  { plans that were made before are used again }
  I := 0;
  while (I < Length(Face.Plans)) and not THbShapePlan(Face.Plans[I]).IsFor(Properties, Features) do Inc(I);
  if I = Length(Face.Plans) then
  begin
    { a new one goes to the end, in the place of the last if there are too
      many }
    Plan := THbShapePlan.Create(Face, Properties, Features);
    if I < kMaxPlans then
      SetLength(Face.Plans, I + 1)
    else
    begin
      Dec(I);
      Face.Plans[I].Free;
    end;
  end
  else
    Plan := Face.Plans[I];
  { to the front }
  while I > 0 do
  begin
    Face.Plans[I] := Face.Plans[I - 1];
    Dec(I);
  end;
  Face.Plans[0] := Plan;
  HbShapeWithPlan(THbShapePlan(Plan), Font, Buffer, Features);
end;

end.
