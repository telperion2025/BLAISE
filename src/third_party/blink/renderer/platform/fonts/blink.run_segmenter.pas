{ blink.run_segmenter - cuts a text into pieces that can be shaped in one go: one
  script, one way to stand in vertical text, and pictures apart from letters.
  After Chromium 150's third_party/blink/renderer/platform/fonts/: shaping/
  run_segmenter.cc, script_run_iterator.cc, orientation_iterator.cc,
  small_caps_iterator.cc, symbols_iterator.cc, utf16_ragel_iterator.h,
  utf16_text_iterator.cc and font_fallback_priority.h, and after
  emoji_presentation_scanner.c of emoji-segmenter 955936be8b391e00835257059607d7c5b72ce744.
  Copyright The Chromium Authors and 2019 Google LLC; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE; the tables of emoji-segmenter
  under the Apache licence 2.0, see licences/emoji-segmenter.txt.

  All of these are records that look at a text which somebody else keeps.

  What is different here:
  - the scanner for pictures knows only what Ragel's tables do in it, and gives
    back a place in the text }
unit blink.run_segmenter;

{$mode delphi}{$H+}{$implicitexceptions off}
{$pointermath on}

{ most text has one script, so a segment is often the whole text }
interface

uses base.strings.string_view, icu.uscript, blink.font_description;

type
  { in which kind of font to look first }
  TFontFallbackPriority = (kPriorityText, kPriorityEmojiText, kPriorityEmojiTextWithVS, kPriorityEmojiEmoji,
    kPriorityEmojiEmojiWithVS, kPriorityInvalid);

  TUtf16TextIterator = record
  private
    FText: PWideChar;
    FOffset, FSize, FStep: LongInt;
  public
    class function Create(const Text: TStringView16): TUtf16TextIterator; static;
    { the character here; half of one gives U+FFFD. False at the end }
    function Consume(out C: LongInt): Boolean;
    procedure Advance; inline;
    property Offset: LongInt read FOffset;
    property Size: LongInt read FSize;
  end;

const
  kMaxScriptCount = 24;
  kMaxBrackets = 32;

type
  TScriptList = record
    Count: LongInt;
    Items: array[0..kMaxScriptCount - 1] of UScriptCode;
    procedure Clear; inline;
    procedure Add(Script: UScriptCode); inline;
    procedure Swap(I, J: LongInt);
    { its place, not looking at those before From; -1 if it isn't there }
    function IndexOf(Script: UScriptCode; From: LongInt = 0): LongInt;
  end;

  TPairedBracketType = (kBracketTypeNone, kBracketTypeOpen, kBracketTypeClose);

  { what is known about characters; tests have one of their own }
  TScriptData = class
  public
    { the one to prefer comes first }
    procedure GetScripts(C: LongInt; out List: TScriptList); virtual;
    function GetPairedBracket(C: LongInt): LongInt; virtual;
    function GetPairedBracketType(C: LongInt): TPairedBracketType; virtual;
  end;

  { pieces in the same script. The ends of a pair of brackets are in the same }
  TScriptRunIterator = record
  private type
    TBracket = record
      C: LongInt;
      Script: UScriptCode;
    end;
  private
    FText: PWideChar;
    FLength: LongInt;
    FBrackets: array[0..kMaxBrackets - 1] of TBracket;
    FBracketCount, FFixupDepth: LongInt;
    FCurrent: TScriptList;
    { of the character to look at, and of the one after it: FAhead says which is which }
    FSets: array[0..1] of TScriptList;
    FAhead: LongInt;
    FAheadCharacter, FAheadPosition: LongInt;
    FCommonPreferred: UScriptCode;
    FData: TScriptData;
    procedure ReadAhead;
    procedure OpenBracket(C: LongInt);
    procedure CloseBracket(C: LongInt);
    function MergeSets: Boolean;
    procedure FixupStack(Script: UScriptCode; ExcludeLast: Boolean);
    function Fetch(out Position, C: LongInt): Boolean;
    function ResolveCurrentScript: UScriptCode; inline;
  public
    { nil: ICU's }
    class function Create(const Text: TStringView16; Data: TScriptData = nil): TScriptRunIterator; static;
    { Limit: where the piece ends. False if there is no more }
    function Consume(out Limit: LongInt; out Script: UScriptCode): Boolean;
  end;

  TRenderOrientation = (kOrientationKeep, kOrientationRotateSideways, kOrientationInvalid);

  { what stands upright and what lies on its side }
  TOrientationIterator = record
  private
    FText: TUtf16TextIterator;
    FAtEnd: Boolean;
  public
    class function Create(const Text: TStringView16): TOrientationIterator; static;
    function Consume(out Limit: LongInt; out Orientation: TRenderOrientation): Boolean;
  end;

  TSmallCapsBehavior = (kSmallCapsSameCase, kSmallCapsUppercaseNeeded, kSmallCapsInvalid);

  { letters that have capitals, and the rest }
  TSmallCapsIterator = record
  private
    FText: TUtf16TextIterator;
    FAtEnd: Boolean;
    FCurrent: TSmallCapsBehavior;
  public
    class function Create(const Text: TStringView16): TSmallCapsIterator; static;
    function Consume(out Limit: LongInt; out Behavior: TSmallCapsBehavior): Boolean;
  end;

  { pictures and text }
  TSymbolsIterator = record
  private
    FText: PWideChar;
    FLength: LongInt;
    FScan, FCursor, FNextEnd: LongInt;
    FNextIsEmoji, FNextHasVS: Boolean;
    function CodePointAt(Place: LongInt): LongInt;
    procedure Step(var Place: LongInt); inline;
    function PeekCodePoint: LongInt;
    function ScanEmojiPresentation(P: LongInt; out IsEmoji, HasVS: Boolean): LongInt;
  public
    class function Create(const Text: TStringView16): TSymbolsIterator; static;
    function Consume(out Limit: LongInt; out Priority: TFontFallbackPriority): Boolean;
  end;

  TRunSegmenterRange = record
    { from Start up to but not including End_ }
    Start, End_: LongInt;
    Script: UScriptCode;
    RenderOrientation: TRenderOrientation;
    Priority: TFontFallbackPriority;
    class function Create(AStart, AnEnd: LongInt; AScript: UScriptCode;
      AnOrientation: TRenderOrientation = kOrientationKeep;
      APriority: TFontFallbackPriority = kPriorityText): TRunSegmenterRange; static;
  end;
  TRunSegmenterRanges = TArray<TRunSegmenterRange>;

  { cuts wherever one of the three finds an end }
  TRunSegmenter = record
  private
    FSize: LongInt;
    FCandidate: TRunSegmenterRange;
    FScripts: TScriptRunIterator;
    FOrientations: TOrientationIterator;
    FSymbols: TSymbolsIterator;
    FHasOrientations, FAtEnd: Boolean;
    FLastSplit, FScriptPosition, FOrientationPosition, FSymbolsPosition: LongInt;
  public
    class function Create(const Text: TStringView16; Orientation: TFontOrientation): TRunSegmenter; static;
    function Consume(out Range: TRunSegmenterRange): Boolean;
  end;

function IsNonTextFallbackPriority(Priority: TFontFallbackPriority): Boolean; inline;
{ the text says with a selector which form it wants }
function HasVSFallbackPriority(Priority: TFontFallbackPriority): Boolean; inline;
function IsEmojiPresentationEmoji(Priority: TFontFallbackPriority): Boolean; inline;
function IsTextPresentationEmoji(Priority: TFontFallbackPriority): Boolean; inline;

implementation

uses icu.uchar, icu.normalizer2, blink.character, blink.string_functions;

{ --- which fonts first --- }

function IsNonTextFallbackPriority(Priority: TFontFallbackPriority): Boolean;
begin
  Result := Priority in [kPriorityEmojiText..kPriorityEmojiEmojiWithVS];
end;

function HasVSFallbackPriority(Priority: TFontFallbackPriority): Boolean;
begin
  Result := Priority in [kPriorityEmojiTextWithVS, kPriorityEmojiEmojiWithVS];
end;

function IsEmojiPresentationEmoji(Priority: TFontFallbackPriority): Boolean;
begin
  Result := Priority in [kPriorityEmojiEmoji, kPriorityEmojiEmojiWithVS];
end;

function IsTextPresentationEmoji(Priority: TFontFallbackPriority): Boolean;
begin
  Result := Priority in [kPriorityEmojiText, kPriorityEmojiTextWithVS];
end;

{ --- TUtf16TextIterator --- }

{ stands for half of a character of two units, which is no character }
const
  kReplacementCharacter = $FFFD;

class function TUtf16TextIterator.Create(const Text: TStringView16): TUtf16TextIterator;
begin
  Result.FText := Text.Data;
  Result.FSize := Text.Len;
  Result.FOffset := 0;
  Result.FStep := 0;
end;

{ gives the same one again until Advance is called }
function TUtf16TextIterator.Consume(out C: LongInt): Boolean;
begin
  if FOffset >= FSize then Exit(False);
  C := Ord(FText[FOffset]);
  FStep := 1;
  { only these can be half of a character }
  if C and $FFFFF800 = $D800 then
    if IsLead(C) and (FOffset + 1 < FSize) and IsTrail(Ord(FText[FOffset + 1])) then
    begin
      C := Supplementary(C, Ord(FText[FOffset + 1]));
      FStep := 2;
    end
    else C := kReplacementCharacter;
  Result := True;
end;

procedure TUtf16TextIterator.Advance;
begin
  Inc(FOffset, FStep);
end;

{ --- TScriptList --- }

procedure TScriptList.Clear;
begin
  Count := 0;
end;

{ more than there is room for are left out; no character has so many }
procedure TScriptList.Add(Script: UScriptCode);
begin
  if Count = kMaxScriptCount then Exit;
  Items[Count] := Script;
  Inc(Count);
end;

{ the first is the one that is preferred }
procedure TScriptList.Swap(I, J: LongInt);
var Script: UScriptCode;
begin
  Script := Items[I];
  Items[I] := Items[J];
  Items[J] := Script;
end;

{ the list is short, so it is searched from the start }
function TScriptList.IndexOf(Script: UScriptCode; From: LongInt): LongInt;
begin
  for Result := From to Count - 1 do
    if Items[Result] = Script then Exit;
  Result := -1;
end;

{ --- TScriptData --- }

const
  { a bracket that is surely Chinese or Japanese, to ask for the scripts of all such
    brackets }
  kLeftCornerBracket = $300C;

function ScriptForOpenType(C: LongInt): UScriptCode;
begin
  Result := uscript_getScript(C);
  { one shapes both }
  if (Result = USCRIPT_KATAKANA) or (Result = USCRIPT_KATAKANA_OR_HIRAGANA) then Result := USCRIPT_HIRAGANA;
end;

{ scripts that stand next to each other in the same sentence }
function IsHanScript(Script: UScriptCode): Boolean; inline;
begin
  Result := (Script = USCRIPT_HAN) or (Script = USCRIPT_HIRAGANA) or (Script = USCRIPT_BOPOMOFO);
end;

{ the first of these that the characters so far allow }
function FirstHanScript(const List: TScriptList): UScriptCode;
var I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    if IsHanScript(List.Items[I]) then Exit(List.Items[I]);
  Result := USCRIPT_INVALID_CODE;
end;

procedure ExtensionsOf(C: LongInt; out List: TScriptList);
var Script: UScriptCode;
begin
  List.Clear;
  { one place stays free for the script itself }
  for Script in uscript_getScriptExtensions(C) do
    if List.Count < kMaxScriptCount - 1 then List.Add(Script);
end;

{ Latin goes last, and else the one with the lowest number first, from place First }
procedure PreferLowest(var List: TScriptList; First: LongInt);
var I: LongInt;
begin
  for I := First + 1 to List.Count - 1 do
    if (List.Items[First] = USCRIPT_LATIN) or (List.Items[I] < List.Items[First]) then List.Swap(First, I);
end;

{ which scripts a character may belong to, the most likely first }
procedure TScriptData.GetScripts(C: LongInt; out List: TScriptList);
var Primary: UScriptCode; Found: LongInt;
begin
  { letters of ASCII are known without asking ICU }
  if C < $80 then
  begin
    List.Count := 1;
    if C or $20 in [Ord('a')..Ord('z')] then List.Items[0] := USCRIPT_LATIN else List.Items[0] := USCRIPT_COMMON;
    Exit;
  end;
  ExtensionsOf(C, List);
  Primary := ScriptForOpenType(C);
  { it is already in the first place }
  if Primary = List.Items[0] then Exit;
  if (Primary <> USCRIPT_INHERITED) and (Primary <> USCRIPT_COMMON) and (Primary <> USCRIPT_INVALID_CODE) then
  begin
    { it comes from the second place on, as the first was just looked at }
    Found := List.IndexOf(Primary, 1);
    if Found < 0 then
    begin
      { it is missing among the extensions }
      Found := List.Count;
      List.Add(Primary);
    end;
    List.Swap(0, Found);
  end
  else if Primary = USCRIPT_COMMON then
  begin
    if List.Count = 1 then
    begin
      { of one script only, but common: the script counts only if nothing else is there }
      List.Add(Primary);
      List.Swap(0, 1);
    end
    else PreferLowest(List, 0);
  end
  else
  begin
    { a mark: it takes the script of the letter below it, and if that has none, this }
    List.Add(List.Items[0]);
    List.Items[0] := Primary;
    PreferLowest(List, 1);
  end;
end;

function TScriptData.GetPairedBracket(C: LongInt): LongInt;
begin
  Result := u_getBidiPairedBracket(C);
end;

function TScriptData.GetPairedBracketType(C: LongInt): TPairedBracketType;
begin
  Result := TPairedBracketType(Ord(u_bidiPairedBracketType(C)));
end;

var
  IcuScriptData: TScriptData;

{ --- TScriptRunIterator --- }

{ the first character is read ahead, as Fetch always gives the one before }
class function TScriptRunIterator.Create(const Text: TStringView16; Data: TScriptData): TScriptRunIterator;
begin
  Result.FText := Text.Data;
  Result.FLength := Text.Len;
  Result.FBracketCount := 0;
  Result.FFixupDepth := 0;
  Result.FAhead := 1;
  Result.FAheadCharacter := 0;
  Result.FAheadPosition := 0;
  Result.FCommonPreferred := USCRIPT_COMMON;
  if Data = nil then Result.FData := IcuScriptData else Result.FData := Data;
  Result.FCurrent.Clear;
  Result.FSets[0].Clear;
  Result.FSets[1].Clear;
  if Text.Len = 0 then Exit;
  Result.FCurrent.Add(USCRIPT_COMMON);
  Result.ReadAhead;
end;

{ reads a whole character, and what is known about it }
procedure TScriptRunIterator.ReadAhead;
begin
  FAheadCharacter := Ord(FText[FAheadPosition]);
  Inc(FAheadPosition);
  if IsLead(FAheadCharacter) and (FAheadPosition < FLength) and IsTrail(Ord(FText[FAheadPosition])) then
  begin
    FAheadCharacter := Supplementary(FAheadCharacter, Ord(FText[FAheadPosition]));
    Inc(FAheadPosition);
  end;
  FData.GetScripts(FAheadCharacter, FSets[FAhead]);
end;

{ goes on as long as all characters can be in one script }
function TScriptRunIterator.Consume(out Limit: LongInt; out Script: UScriptCode): Boolean;
var Position, C: LongInt; Kind: TPairedBracketType;
begin
  { the end was reported before }
  if FCurrent.Count = 0 then Exit(False);
  while Fetch(Position, C) do
  begin
    Kind := FData.GetPairedBracketType(C);
    { brackets have no script of their own, so both ends must get the same }
    case Kind of
      kBracketTypeOpen: OpenBracket(C);
      kBracketTypeClose: CloseBracket(C);
    end;
    { this character has nothing in common with those before it }
    if not MergeSets then
    begin
      Limit := Position;
      Script := ResolveCurrentScript;
      { an opening bracket belongs to what comes after it }
      FixupStack(Script, Kind = kBracketTypeOpen);
      { the next piece begins with what this character allows }
      FCurrent := FSets[1 - FAhead];
      Exit(True);
    end;
  end;
  { the text ended }
  Limit := FLength;
  Script := ResolveCurrentScript;
  FCurrent.Clear;
  Result := True;
end;

{ remembers the bracket, until it is known in which script it stands }
procedure TScriptRunIterator.OpenBracket(C: LongInt);
var Next: ^TScriptList;
begin
  { deeper than anybody writes: the outermost is forgotten }
  if FBracketCount = kMaxBrackets then
  begin
    Move(FBrackets[1], FBrackets[0], (kMaxBrackets - 1) * SizeOf(TBracket));
    Dec(FBracketCount);
    if FFixupDepth = kMaxBrackets then Dec(FFixupDepth);
  end;
  { a wide bracket belongs to Chinese or Japanese even though all scripts may use it }
  Next := @FSets[1 - FAhead];
  if (Next^.Count = 1) and (Next^.Items[0] = USCRIPT_COMMON) and (C >= $80) then
    if u_eastAsianWidth(C) in [TEastAsianWidth.Wide, TEastAsianWidth.Fullwidth, TEastAsianWidth.Halfwidth] then
      ExtensionsOf(kLeftCornerBracket, Next^);
  { the script is filled in by FixupStack }
  FBrackets[FBracketCount].C := C;
  FBrackets[FBracketCount].Script := USCRIPT_COMMON;
  Inc(FBracketCount);
  Inc(FFixupDepth);
end;

{ gives a closing bracket the script of its partner }
procedure TScriptRunIterator.CloseBracket(C: LongInt);
var Target, I, Popped: LongInt; Script, Han: UScriptCode; Next: ^TScriptList;
begin
  if FBracketCount = 0 then Exit;
  Target := FData.GetPairedBracket(C);
  { the innermost of its kind }
  for I := FBracketCount - 1 downto 0 do
    if FBrackets[I].C = Target then
    { it is found, so it leaves the stack with all above it }
    begin
      Script := FBrackets[I].Script;
      { the text may have become more exact since, for example from Han to Hiragana }
      if IsHanScript(Script) then
      begin
        Han := FirstHanScript(FCurrent);
        if Han <> USCRIPT_INVALID_CODE then Script := Han;
      end;
      if Script <> USCRIPT_COMMON then
      begin
        Next := @FSets[1 - FAhead];
        Next^.Clear;
        Next^.Add(Script);
      end;
      { those inside of it that were never closed }
      Popped := FBracketCount - 1 - I;
      Dec(FBracketCount, Popped);
      if FFixupDepth > Popped then Dec(FFixupDepth, Popped) else FFixupDepth := 0;
      Exit;
    end;
end;

{ FCurrent becomes what it has in common with the scripts of the character. False: nothing }
function TScriptRunIterator.MergeSets: Boolean;
var Next: ^TScriptList; Priority: UScriptCode; HavePriority: Boolean; I, NextFrom, Written: LongInt;
begin
  Next := @FSets[1 - FAhead];
  { nothing in common can come of an empty list }
  if (Next^.Count = 0) or (FCurrent.Count = 0) then Exit(False);
  { the one that was preferred so far }
  Priority := FCurrent.Items[0];
  { a common character fits everywhere }
  if Next^.Items[0] <= USCRIPT_INHERITED then
  begin
    { only one script uses this character: worth to know if nothing better comes }
    if (Next^.Count = 2) and (Priority <= USCRIPT_INHERITED) and (FCommonPreferred = USCRIPT_COMMON) then
      FCommonPreferred := Next^.Items[1];
    Exit(True);
  end;
  { only common characters so far: the first real one decides }
  if Priority <= USCRIPT_INHERITED then
  begin
    FCurrent := Next^;
    Exit(True);
  end;
  { the preferred one is allowed by this character too }
  HavePriority := Next^.IndexOf(Priority) >= 0;
  { there was only one left, so it is this or nothing }
  if FCurrent.Count = 1 then Exit(HavePriority);
  NextFrom := 0;
  if not HavePriority then
  begin
    { then that of the character, if it is among the others here }
    Priority := Next^.Items[0];
    NextFrom := 1;
    HavePriority := FCurrent.IndexOf(Priority, 1) >= 0;
  end;
  Written := 0;
  { it goes first again }
  if HavePriority then
  begin
    FCurrent.Items[0] := Priority;
    Written := 1;
  end;
  if NextFrom < Next^.Count then
    { the others stay only if the character allows them }
    for I := 1 to FCurrent.Count - 1 do
      if Next^.IndexOf(FCurrent.Items[I], NextFrom) >= 0 then
      begin
        FCurrent.Items[Written] := FCurrent.Items[I];
        Inc(Written);
      end;
  if Written = 0 then Exit(False);
  FCurrent.Count := Written;
  Result := True;
end;

{ the brackets opened in this piece are in its script }
procedure TScriptRunIterator.FixupStack(Script: UScriptCode; ExcludeLast: Boolean);
var Count, I: LongInt;
begin
  Count := FFixupDepth;
  if Count <= 0 then Exit;
  if Count > FBracketCount then Count := FBracketCount;
  I := FBracketCount - 1;
  { the last one was opened just now and is for the next piece }
  if ExcludeLast then
  begin
    Dec(I);
    Dec(Count);
    FFixupDepth := 1;
  end
  else FFixupDepth := 0;
  while Count > 0 do
  begin
    FBrackets[I].Script := Script;
    Dec(I);
    Dec(Count);
  end;
end;

{ the next character. A mark that is only for some scripts makes the common character before it one of those }
function TScriptRunIterator.Fetch(out Position, C: LongInt): Boolean;
var Ahead, Next: ^TScriptList;
begin
  { past the last character }
  if FAheadPosition > FLength then Exit(False);
  C := FAheadCharacter;
  Position := FAheadPosition - 1 - Ord(C >= $10000);
  { the one read last time becomes the current one, and its place is free for the next }
  Next := @FSets[FAhead];
  FAhead := 1 - FAhead;
  Ahead := @FSets[FAhead];
  { the last character has nothing after it }
  if FAheadPosition = FLength then
  begin
    Inc(FAheadPosition);
    Exit(True);
  end;
  ReadAhead;
  if Ahead^.Count = 0 then Exit(False);
  { a mark goes with the letter before it }
  if (Ahead^.Items[0] = USCRIPT_INHERITED) and (Ahead^.Count > 1) then
  begin
    if Next^.Items[0] = USCRIPT_COMMON then
    begin
      Next^.Count := Ahead^.Count - 1;
      Move(Ahead^.Items[1], Next^.Items[0], Next^.Count * SizeOf(UScriptCode));
    end;
    { from now on it counts as a mark only }
    Ahead^.Count := 1;
  end;
  Result := True;
end;

function TScriptRunIterator.ResolveCurrentScript: UScriptCode;
begin
  { the first is the preferred one }
  Result := FCurrent.Items[0];
  { only common characters were there }
  if Result = USCRIPT_COMMON then Result := FCommonPreferred;
end;

{ --- TOrientationIterator --- }

class function TOrientationIterator.Create(const Text: TStringView16): TOrientationIterator;
begin
  Result.FText := TUtf16TextIterator.Create(Text);
  Result.FAtEnd := Text.Len = 0;
end;

{ marks stay with the letter before them, whatever they would do alone }
function TOrientationIterator.Consume(out Limit: LongInt; out Orientation: TRenderOrientation): Boolean;
var Current, Previous: TRenderOrientation; C: LongInt;
begin
  if FAtEnd then Exit(False);
  Current := kOrientationInvalid;
  while FText.Consume(C) do
  begin
    { only the first character of what a reader sees as one decides }
    if (Current = kOrientationInvalid) or not IsGraphemeExtended(C) then
    begin
      Previous := Current;
      if IsUprightInMixedVertical(C) then Current := kOrientationKeep else Current := kOrientationRotateSideways;
      if (Previous <> Current) and (Previous <> kOrientationInvalid) then
      begin
        { the change is here; the character is looked at again next time }
        Limit := FText.Offset;
        Orientation := Previous;
        Exit(True);
      end;
    end;
    FText.Advance;
  end;
  { the rest of the text is one piece }
  Limit := FText.Size;
  Orientation := Current;
  FAtEnd := True;
  Result := True;
end;

{ --- TSmallCapsIterator --- }

class function TSmallCapsIterator.Create(const Text: TStringView16): TSmallCapsIterator;
begin
  Result.FText := TUtf16TextIterator.Create(Text);
  Result.FAtEnd := Text.Len = 0;
  Result.FCurrent := kSmallCapsInvalid;
end;

{ cuts where letters with capitals begin or end }
function TSmallCapsIterator.Consume(out Limit: LongInt; out Behavior: TSmallCapsBehavior): Boolean;
var C: LongInt; Previous: TSmallCapsBehavior;
begin
  if FAtEnd then Exit(False);
  while FText.Consume(C) do
  begin
    Previous := FCurrent;
    { marks go with their letter }
    if GetCombiningClass(C) = 0 then
      if u_hasBinaryProperty(C, TBinaryProperty.ChangesWhenUppercased) then FCurrent := kSmallCapsUppercaseNeeded
      else FCurrent := kSmallCapsSameCase;
    if (Previous <> FCurrent) and (Previous <> kSmallCapsInvalid) then
    begin
      Limit := FText.Offset;
      Behavior := Previous;
      Exit(True);
    end;
    FText.Advance;
  end;
  Limit := FText.Size;
  Behavior := FCurrent;
  FAtEnd := True;
  Result := True;
end;

{ --- TSymbolsIterator --- }

{ the tables that Ragel makes of emoji_presentation_scanner.rl }
const
  { the first and the last kind for which each state has ways }
  kTransKeys: array[0..25] of Byte = (0, 13, 14, 15, 0, 13, 9, 12, 10, 12, 10, 10, 4, 12, 4, 12, 6, 6, 9, 12, 8, 8, 8,
    10, 9, 14);
  { how many ways each has }
  kKeySpans: array[0..12] of Byte = (14, 2, 14, 4, 3, 1, 9, 9, 1, 4, 1, 3, 6);
  { where they begin in the next table }
  kIndexOffsets: array[0..12] of Byte = (0, 15, 18, 33, 38, 42, 44, 54, 64, 66, 71, 73, 77);
  { which way it is }
  kIndices: array[0..83] of Byte = (1, 1, 1, 2, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 4, 5, 3, 6, 6, 7, 8, 9, 9, 10, 11, 9,
    9, 9, 9, 9, 12, 9, 5, 13, 14, 15, 0, 13, 16, 17, 16, 13, 0, 17, 16, 16, 16, 16, 16, 13, 16, 17, 16, 17, 16, 16, 16,
    16, 5, 13, 14, 15, 16, 5, 18, 5, 13, 19, 20, 18, 14, 21, 23, 22, 13, 22, 5, 13, 14, 15, 16, 4, 16);
  { the state that it leads to }
  kTransTargets: array[0..23] of Byte = (2, 4, 6, 2, 1, 2, 3, 3, 7, 2, 8, 9, 12, 0, 2, 5, 2, 5, 2, 10, 11, 2, 2, 2);
  { what is to be done on the way }
  kTransActions: array[0..23] of Byte = (1, 2, 2, 3, 0, 4, 7, 2, 2, 8, 0, 7, 2, 0, 9, 10, 11, 2, 12, 0, 10, 13, 14,
    15);
  { the way to take when the text is at its end }
  kEofTrans: array[0..12] of Byte = (1, 4, 0, 1, 17, 1, 17, 17, 19, 19, 22, 23, 17);
  kStartState = 2;

{ a place in the middle of a character gives the whole one }
function TSymbolsIterator.CodePointAt(Place: LongInt): LongInt;
begin
  Result := Ord(FText[Place]);
  if IsLead(Result) and (Place + 1 < FLength) and IsTrail(Ord(FText[Place + 1])) then
    Result := Supplementary(Result, Ord(FText[Place + 1]))
  else if IsTrail(Result) and (Place > 0) and IsLead(Ord(FText[Place - 1])) then
    Result := Supplementary(Ord(FText[Place - 1]), Result);
end;

{ one or two units on }
procedure TSymbolsIterator.Step(var Place: LongInt);
begin
  if IsLead(Ord(FText[Place])) and (Place + 1 < FLength) and IsTrail(Ord(FText[Place + 1])) then Inc(Place);
  Inc(Place);
end;

{ the character after the one at FScan }
function TSymbolsIterator.PeekCodePoint: LongInt;
var Place: LongInt;
begin
  Place := FScan;
  Step(Place);
  if Place < FLength then Result := CodePointAt(Place) else Result := kReplacementCharacter;
end;

{ where the piece that starts at P ends }
function TSymbolsIterator.ScanEmojiPresentation(P: LongInt; out IsEmoji, HasVS: Boolean): LongInt;
var State, Transition, Category, Span, Act, Ending: LongInt;

  function Found(Emoji, Selector: Boolean): Boolean;
  begin
    IsEmoji := Emoji;
    HasVS := Selector;
    Result := True;
  end;

  { True: the piece is complete. Ending is where it ends so far }
  function Run: Boolean;
  begin
    { where the way leads }
    State := kTransTargets[Transition];
    Result := False;
    case kTransActions[Transition] of
      { with the character here }
      4, 8, 9, 15:
      begin
        Ending := P;
        Step(Ending);
        case kTransActions[Transition] of
          9: Result := Found(False, True);
          15: Result := Found(True, True);
          4: Result := Found(True, False);
          8: Result := Found(False, False);
        end;
      end;
      { without it }
      11..14:
      begin
        Ending := P;
        case kTransActions[Transition] of
          13: Result := Found(False, True);
          14: Result := Found(True, True);
          11: Result := Found(True, False);
          12: Result := Found(False, False);
        end;
      end;
      { as far as it was complete }
      3: Result := Found(True, False);
      1:
        case Act of
          2: Result := Found(True, True);
          3: Result := Found(True, False);
          4: Result := Found(False, False);
        end;
      { complete so far, but it may go on }
      2, 7, 10:
      begin
        Ending := P;
        Step(Ending);
        case kTransActions[Transition] of
          10: Act := 2;
          2: Act := 3;
          7: Act := 4;
        end;
      end;
    end;
  end;

begin
  { at the beginning nothing was read }
  State := kStartState;
  Act := 0;
  Ending := 0;
  while P < FLength do
  begin
    { the kind of character, such as a base, a selector or a flag letter }
    Category := Ord(GetEmojiSegmentationCategory(CodePointAt(P)));
    { a kind for which the state has no way of its own takes the last one }
    Span := kKeySpans[State];
    if (kTransKeys[State * 2] <= Category) and (Category <= kTransKeys[State * 2 + 1]) then
      Span := Category - kTransKeys[State * 2];
    Transition := kIndices[kIndexOffsets[State] + Span];
    if Run then Exit(Ending);
    Step(P);
  end;
  { at the end of the text there may be something left to finish }
  while kEofTrans[State] > 0 do
  begin
    Transition := kEofTrans[State] - 1;
    if Run then Exit(Ending);
    Step(P);
  end;
  { whatever is left is text }
  Found(False, False);
  Result := P;
end;

{ scans one piece ahead, as Consume compares it with the one before }
class function TSymbolsIterator.Create(const Text: TStringView16): TSymbolsIterator;
begin
  Result.FText := Text.Data;
  Result.FLength := Text.Len;
  Result.FScan := 0;
  Result.FCursor := 0;
  Result.FNextEnd := 0;
  Result.FNextIsEmoji := False;
  Result.FNextHasVS := False;
  if Text.Len > 0 then
    Result.FNextEnd := Result.ScanEmojiPresentation(0, Result.FNextIsEmoji, Result.FNextHasVS);
end;

{ joins pieces of the same kind }
function TSymbolsIterator.Consume(out Limit: LongInt; out Priority: TFontFallbackPriority): Boolean;
var IsEmoji, HasVS: Boolean;
begin
  if FCursor >= FLength then Exit(False);
  repeat
    { the piece that was scanned ahead becomes the current one }
    FCursor := FNextEnd;
    IsEmoji := FNextIsEmoji;
    HasVS := FNextHasVS;
    if FCursor >= FLength then Break;
    { most characters can't be in a picture: no need to look closer }
    if not IsEmoji and not MaybeEmojiPresentation(PeekCodePoint) then
    begin
      Step(FScan);
      FNextEnd := FScan;
      FNextHasVS := False;
      Continue;
    end;
    { now it has to be looked at closely }
    FScan := FCursor;
    FNextEnd := ScanEmojiPresentation(FScan, FNextIsEmoji, FNextHasVS);
  until (IsEmoji <> FNextIsEmoji) or (HasVS <> FNextHasVS);
  { the form chosen with a selector is more important than what the character is by
    itself }
  if HasVS then
    if IsEmoji then Priority := kPriorityEmojiEmojiWithVS else Priority := kPriorityEmojiTextWithVS
  else if IsEmoji then Priority := kPriorityEmojiEmoji
  else Priority := kPriorityText;
  Limit := FCursor;
  Result := True;
end;

{ --- TRunSegmenter --- }

class function TRunSegmenterRange.Create(AStart, AnEnd: LongInt; AScript: UScriptCode;
  AnOrientation: TRenderOrientation; APriority: TFontFallbackPriority): TRunSegmenterRange;
begin
  Result.Start := AStart;
  Result.End_ := AnEnd;
  Result.Script := AScript;
  Result.RenderOrientation := AnOrientation;
  Result.Priority := APriority;
end;

{ all three run over the same text by themselves }
class function TRunSegmenter.Create(const Text: TStringView16; Orientation: TFontOrientation): TRunSegmenter;
begin
  Result.FSize := Text.Len;
  Result.FCandidate := TRunSegmenterRange.Create(0, 0, USCRIPT_INVALID_CODE);
  Result.FScripts := TScriptRunIterator.Create(Text);
  Result.FSymbols := TSymbolsIterator.Create(Text);
  { only mixed vertical text has letters of both kinds }
  Result.FHasOrientations := Orientation = kFontVerticalMixed;
  if Result.FHasOrientations then Result.FOrientations := TOrientationIterator.Create(Text);
  Result.FAtEnd := Text.Len = 0;
  Result.FLastSplit := 0;
  Result.FScriptPosition := 0;
  Result.FOrientationPosition := 0;
  Result.FSymbolsPosition := 0;
end;

{ each iterator is moved on until it is ahead of the last cut }
function TRunSegmenter.Consume(out Range: TRunSegmenterRange): Boolean;
begin
  if FAtEnd then Exit(False);
  while (FScriptPosition <= FLastSplit) and (FScriptPosition < FSize) do
    if not FScripts.Consume(FScriptPosition, FCandidate.Script) then Break;
  while (FSymbolsPosition <= FLastSplit) and (FSymbolsPosition < FSize) do
    if not FSymbols.Consume(FSymbolsPosition, FCandidate.Priority) then Break;
  if FHasOrientations then
    while (FOrientationPosition <= FLastSplit) and (FOrientationPosition < FSize) do
      if not FOrientations.Consume(FOrientationPosition, FCandidate.RenderOrientation) then Break;
  { the nearest end of the three is the next cut }
  FLastSplit := FScriptPosition;
  if FSymbolsPosition < FLastSplit then FLastSplit := FSymbolsPosition;
  if FHasOrientations and (FOrientationPosition < FLastSplit) then FLastSplit := FOrientationPosition;
  { without gaps: each begins where the last one ended }
  FCandidate.Start := FCandidate.End_;
  FCandidate.End_ := FLastSplit;
  Range := FCandidate;
  { this was the last piece }
  FAtEnd := FLastSplit = FSize;
  Result := True;
end;

initialization
  IcuScriptData := TScriptData.Create;

finalization
  IcuScriptData.Free;

end.
