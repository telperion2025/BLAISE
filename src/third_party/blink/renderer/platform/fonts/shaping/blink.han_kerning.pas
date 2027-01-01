{ blink.han_kerning - Chinese and Japanese punctuation has room on one side, and
  loses it next to other punctuation: text-spacing-trim. After Chromium 150's
  third_party/blink/renderer/platform/fonts/shaping/han_kerning.cc and .h,
  HarfBuzzShaper::GetGlyphData of harfbuzz_shaper.cc, and ../opentype/
  open_type_features.cc. Copyright 2023, 2024 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - TextSpacingTrimFallback2 is off in this version, and with it ApplyKerning
    is left out. }
unit blink.han_kerning;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$excessprecision off}

interface

uses base.strings.string_view, blink.layout_locale, blink.character, blink.font_description, blink.simple_font_data,
  harfbuzz.shaper;

type
  THanKerningOptions = record
    IsHorizontal, IsLineStart: Boolean;
    { the first or the last character loses its room, whatever is next to it }
    ApplyStart, ApplyEnd: Boolean;
  end;

  { of one segment of a text }
  THanKerning = record
  private
    FMayApply, FIsStartPrevUsed, FIsEndNextUsed: Boolean;
    FSegmentStart, FSegmentEnd, FLastStart, FLastEnd: LongInt;
    FLastFontData: THanKerningFontData;
    { of the characters that an earlier font has shaped; nil if there was none }
    FCharTypes: TArray<THanKerningCharType>;
    { UseCache: an earlier font may have been the one that has this character }
    function CharTypeAt(const Text: UnicodeString; Index: LongInt; const FontData: THanKerningFontData;
      UseCache: Boolean = False): THanKerningCharType;
  public
    { where the glyphs would be others without what is before }
    UnsafeToBreakBefore: TArray<LongInt>;
    class function Create(const Text: UnicodeString; Start, End_: LongInt; const Description: TFontDescription):
      THanKerning; static;
    { False: the font has nothing for it. Otherwise what HarfBuzz is to be asked for is added to Features }
    function AppendFontFeatures(const Text: UnicodeString; Start, End_: LongInt; Font: TSimpleFontData;
      Locale: TLayoutLocale; const Options: THanKerningOptions; var Features: THbFeatures): Boolean;
    { some of what was shaped last goes to another font }
    procedure PrepareFallback(const Text: UnicodeString);
    property MayApply: Boolean read FMayApply;
  end;

function MayApplyHanKerning(const Text: TStringView16): Boolean;
function GetHanKerningCharTypeOfFont(C: WideChar; const FontData: THanKerningFontData): THanKerningCharType;
function ShouldKern(CharType, LastType: THanKerningCharType): Boolean; inline;
function ShouldKernLast(CharType, LastType: THanKerningCharType): Boolean; inline;

implementation

uses gfx.geometry, harfbuzz.unicode, harfbuzz.buffer, harfbuzz.layout, harfbuzz.shape;

const
  { a font that is asked for one of these is left alone }
  kExclusiveFeatures: array[0..8] of AnsiString = ('halt', 'hwid', 'palt', 'pwid', 'qwid', 'twid', 'valt', 'vhal',
    'vpal');

{ a quick look that may say yes for nothing, but never no by mistake }
function MayApplyHanKerning(const Text: TStringView16): Boolean;
var I: SizeInt;
begin
  for I := 0 to Text.Len - 1 do
    if MaybeHanKerningOpenOrCloseFast(Ord(Text.Data[I])) then
      Exit(True);
  Result := False;
end;

{ an opening bracket loses the room at its left behind other punctuation }
function ShouldKern(CharType, LastType: THanKerningCharType): Boolean;
begin
  Result := (CharType = THanKerningCharType.kOpen) and (LastType in [THanKerningCharType.kOpen,
    THanKerningCharType.kMiddle, THanKerningCharType.kClose, THanKerningCharType.kOpenNarrow]);
end;

{ a closing one loses the room at its right before other punctuation }
function ShouldKernLast(CharType, LastType: THanKerningCharType): Boolean;
begin
  Result := (LastType = THanKerningCharType.kClose) and (CharType in [THanKerningCharType.kClose,
    THanKerningCharType.kMiddle, THanKerningCharType.kCloseNarrow]);
end;

{ where a font puts a dot or a colon in its square decides how it behaves }
function GetHanKerningCharTypeOfFont(C: WideChar; const FontData: THanKerningFontData): THanKerningCharType;
begin
  Result := GetHanKerningCharType(Ord(C));
  case Result of
    { in Chinese of Taiwan it is in the middle, elsewhere in a corner }
    THanKerningCharType.kDot:
      Result := FontData.TypeForDot;
    THanKerningCharType.kColon:
      Result := FontData.TypeForColon;
    THanKerningCharType.kSemicolon:
      Result := FontData.TypeForSemicolon;
    { quotes are wide in Chinese and narrow in English text, though they are the
      same characters }
    THanKerningCharType.kOpenQuote:
      if FontData.IsQuoteFullwidth then
        Result := THanKerningCharType.kOpen
      else
        Result := THanKerningCharType.kOpenNarrow;
    THanKerningCharType.kCloseQuote:
      if FontData.IsQuoteFullwidth then
        Result := THanKerningCharType.kClose
      else
        Result := THanKerningCharType.kCloseNarrow;
  end;
end;

{ ---------------------------------------------------- THanKerning --- }

{ most text has no such punctuation, and that is found out here once }
class function THanKerning.Create(const Text: UnicodeString; Start, End_: LongInt;
  const Description: TFontDescription): THanKerning;
begin
  Result := Default(THanKerning);
  Result.FMayApply := (Description.TextSpacingTrim <> kSpaceAll) and
    MayApplyHanKerning(SV(PWideChar(Text) + Start, End_ - Start));
  Result.FSegmentStart := Start;
  Result.FSegmentEnd := End_;
end;

{ what an earlier font showed counts more than what this one would }
function THanKerning.CharTypeAt(const Text: UnicodeString; Index: LongInt; const FontData: THanKerningFontData;
  UseCache: Boolean): THanKerningCharType;
begin
  if UseCache and (FCharTypes <> nil) and (FCharTypes[Index] <> THanKerningCharType.kInvalid) then
    Exit(FCharTypes[Index]);
  Result := GetHanKerningCharTypeOfFont(Text[Index + 1], FontData);
  if FCharTypes <> nil then
    FCharTypes[Index] := Result;
end;

{ which characters get half their width is told to HarfBuzz as features for
  single characters }
function THanKerning.AppendFontFeatures(const Text: UnicodeString; Start, End_: LongInt; Font: TSimpleFontData;
  Locale: TLayoutLocale; const Options: THanKerningOptions; var Features: THbFeatures): Boolean;
var
  FontData: THanKerningFontData;
  Feature: THbFeature;
  Name: AnsiString;
  Tag: THbTag;
  CharType, LastType: THanKerningCharType;
  I: LongInt;

  { one character at Index is set to half its width }
  procedure Kern(Index: LongInt);
  begin
    Insert(HbFeature(Tag, 1, Index, Index + 1), Features, Length(Features));
  end;

  { cutting the line here would change the character, so it must be shaped again
    then }
  procedure SetUnsafe(Index: LongInt);
  begin
    Insert(Index, UnsafeToBreakBefore, Length(UnsafeToBreakBefore));
  end;

begin
  Result := False;
  { only a part of the segment: the punctuation may be in the rest }
  if ((Start <> FSegmentStart) or (End_ <> FSegmentEnd)) and
    not MayApplyHanKerning(SV(PWideChar(Text) + Start, End_ - Start)) then
    Exit;
  FontData := Font.HanKerningData(Locale, Options.IsHorizontal);
  { the font has no half widths }
  if not FontData.HasAlternateSpacing then
    Exit;
  for Feature in Features do
    if Feature.Value <> 0 then
      for Name in kExclusiveFeatures do
        if HbTag(Name) = Feature.Tag then
          Exit;
  { the same feature under its two names }
  if Options.IsHorizontal then
    Tag := HbTag('halt')
  else
    Tag := HbTag('vhal');
  { remembered for PrepareFallback }
  FLastStart := Start;
  FLastEnd := End_;
  FIsStartPrevUsed := False;
  FIsEndNextUsed := False;
  FLastFontData := FontData;
  Result := True;

  { the character before the text may be punctuation too }
  if Options.ApplyStart then
  begin
    Kern(Start);
    SetUnsafe(Start);
    LastType := CharTypeAt(Text, Start, FontData);
  end
  { the text before belongs to the same line }
  else if (Start > 0) and not Options.IsLineStart then
  begin
    FIsStartPrevUsed := True;
    LastType := CharTypeAt(Text, Start - 1, FontData, True);
    CharType := CharTypeAt(Text, Start, FontData);
    if ShouldKern(CharType, LastType) then
    begin
      Kern(Start);
      SetUnsafe(Start);
    end;
    LastType := CharType;
  end
  { at the beginning of a line nothing comes before }
  else
    LastType := CharTypeAt(Text, Start, FontData);

  if FontData.HasContextualSpacing then
  begin
    { the font itself does it between two characters of this text }
    if Options.ApplyEnd then
      Kern(End_ - 1)
    { the font does not see the character behind the text, so this pair is done
      here }
    else if End_ < Length(Text) then
    begin
      if End_ - 1 > Start then
        LastType := GetHanKerningCharTypeOfFont(Text[End_], FontData);
      FIsEndNextUsed := True;
      if ShouldKernLast(GetHanKerningCharTypeOfFont(Text[End_ + 1], FontData), LastType) then
        Kern(End_ - 1);
    end;
    Exit;
  end;
  { pair by pair through the text }
  for I := Start + 1 to End_ - 1 do
  begin
    CharType := CharTypeAt(Text, I, FontData);
    if ShouldKernLast(CharType, LastType) then
    begin
      { the one before loses its right half }
      Kern(I - 1);
      SetUnsafe(I);
    end
    else if ShouldKern(CharType, LastType) then
    begin
      { this one loses its left half }
      Kern(I);
      SetUnsafe(I);
    end;
    LastType := CharType;
  end;
  if Options.ApplyEnd then
    Kern(End_ - 1)
  { the pair across the end }
  else if End_ < Length(Text) then
  begin
    FIsEndNextUsed := True;
    if ShouldKernLast(CharTypeAt(Text, End_, FontData, True), LastType) then
      Kern(End_ - 1);
  end;
end;

{ the types are worked out while the font that shaped the characters is still
  known }
procedure THanKerning.PrepareFallback(const Text: UnicodeString);
var I, Start, End_: LongInt;
begin
  { made only when a second font is needed at all }
  if FCharTypes = nil then
  begin
    SetLength(FCharTypes, Length(Text));
    for I := 0 to High(FCharTypes) do
      FCharTypes[I] := THanKerningCharType.kInvalid;
  end;
  Start := FLastStart;
  { one more on each side if it was looked at and no font had it yet }
  if FIsStartPrevUsed and (FCharTypes[Start - 1] = THanKerningCharType.kInvalid) then
    Dec(Start);
  End_ := FLastEnd;
  if FIsEndNextUsed and (FCharTypes[End_] = THanKerningCharType.kInvalid) then
    Inc(End_);
  for I := Start to End_ - 1 do
    FCharTypes[I] := GetHanKerningCharTypeOfFont(Text[I + 1], FLastFontData);
end;

{ ------------------------------------- how the punctuation looks --- }

{ which half of its square a character fills tells what kind it is }
function CharTypeFromBounds(HalfEm: Single; const Bounds: TRectF; IsHorizontal: Boolean): THanKerningCharType;
var Start, Finish: Single;
begin
  if IsHorizontal then
  begin
    Start := Bounds.X;
    Finish := Bounds.Right;
  end
  else
  begin
    Start := Bounds.Y;
    Finish := Bounds.Bottom;
  end;
  { all of it in the first half: like a closing bracket }
  if Finish <= HalfEm then
    Result := THanKerningCharType.kClose
  { all of it in the second half: like an opening one }
  else if Start >= HalfEm then
    Result := THanKerningCharType.kOpen
  { small and in the middle }
  else if (Finish - Start <= HalfEm) and (Start >= HalfEm / 2) then
    Result := THanKerningCharType.kMiddle
  else
    Result := THanKerningCharType.kOther;
end;

{ It is worked out from how a font shapes these characters: all of one kind must look the same }
procedure ComputeHanKerningData(Font: TSimpleFontData; Locale: TLayoutLocale; IsHorizontal: Boolean;
  out Data: THanKerningFontData);
const
  { dots and commas, then the colon, the semicolon, and four quotes }
  kChars: array[0..9] of WideChar = (#$3001, #$3002, #$FF0C, #$FF0E, #$FF1A, #$FF1B, #$201C, #$2018, #$201D, #$2019);
var
  Table: THbLayoutTable;
  Buffer: THarfBuzzBuffer;
  Glyphs: array[0..9] of LongWord;
  Advances: array[0..9] of Single;
  Bounds: array[0..9] of TRectF;
  I: LongInt;
  AlternateTag, ContextualTag: THbTag;

  { of the characters from First to Last. Those without a glyph don't count }
  function CharTypeOf(First, Last: LongInt): THanKerningCharType;
  var
    I: LongInt;
    HasOne: Boolean;
    Advance: Single;
  begin
    Result := THanKerningCharType.kOther;
    { the first with a glyph sets the measure for the others }
    HasOne := False;
    Advance := 0;
    for I := First to Last do
    begin
      if Glyphs[I] = 0 then
        Continue;
      if not HasOne then
      begin
        HasOne := True;
        Advance := Advances[I];
        Result := CharTypeFromBounds(Advance / 2, Bounds[I], IsHorizontal);
      end
      { they differ, so nothing can be said about the kind }
      else if (Advances[I] <> Advance) or
        (CharTypeFromBounds(Advance / 2, Bounds[I], IsHorizontal) <> Result) then
        Exit(THanKerningCharType.kOther);
    end;
  end;

begin
  { until something else is found, no punctuation is special }
  Data := Default(THanKerningFontData);
  Data.TypeForDot := THanKerningCharType.kOther;
  Data.TypeForColon := THanKerningCharType.kOther;
  Data.TypeForSemicolon := THanKerningCharType.kOther;
  if IsHorizontal then
  begin
    AlternateTag := HbTag('halt');
    ContextualTag := HbTag('chws');
  end
  else
  begin
    AlternateTag := HbTag('vhal');
    ContextualTag := HbTag('vchw');
  end;
  Table := Font.PlatformData.GetHarfBuzzFace.Face.Gpos;
  { without half widths there is nothing to do }
  if not Table.HasData or (Table.FindFeature(AlternateTag) = kHbNotFound) then
    Exit;

  Buffer := THarfBuzzBuffer.Create;
  try
    { fonts for several countries choose their forms by the language }
    Buffer.Language := Locale.HarfbuzzLanguage;
    Buffer.Script := HbScriptOf(Locale.GetScriptForHan);
    if IsHorizontal then
      Buffer.Direction := kHbLtr
    else
      Buffer.Direction := kHbTtb;
    Buffer.AddUtf16(@kChars[0], Length(kChars), 0, Length(kChars));
    HbShape(Font.PlatformData.GetHarfBuzzFace.GetScaledFont(nil, not IsHorizontal, Font.PlatformData.Size), Buffer);
    { some have been joined or divided, so they can't be measured one by one }
    if Buffer.Len <> Length(kChars) then
      Exit;
    for I := 0 to High(kChars) do
    begin
      { the glyphs are in another order }
      if Buffer.Info[I].Cluster <> LongWord(I) then
        Exit;
      Glyphs[I] := Buffer.Info[I].Codepoint;
      if IsHorizontal then
        Advances[I] := Buffer.Pos[I].XAdvance / 65536
      else
        Advances[I] := -Buffer.Pos[I].YAdvance / 65536;
      Bounds[I] := Font.BoundsForGlyph(Glyphs[I]);
      { where the shaper would put it }
      Bounds[I].Offset(Buffer.Pos[I].XOffset / 65536, -Buffer.Pos[I].YOffset / 65536);
    end;
  finally
    Buffer.Free;
  end;
  Data.HasAlternateSpacing := True;
  Data.HasContextualSpacing := Table.FindFeature(ContextualTag) <> kHbNotFound;
  { the first four are all dots and commas, which must behave alike }
  Data.TypeForDot := CharTypeOf(0, 3);
  Data.TypeForColon := CharTypeOf(4, 4);
  Data.TypeForSemicolon := CharTypeOf(5, 5);
  { wide only if both the opening and the closing ones are }
  Data.IsQuoteFullwidth := (CharTypeOf(6, 7) = THanKerningCharType.kOpen) and
    (CharTypeOf(8, 9) = THanKerningCharType.kClose);
end;

initialization
  { blink.simple_font_data can't use this unit, so it is called through a
    variable }
  OnHanKerningData := ComputeHanKerningData;
end.
