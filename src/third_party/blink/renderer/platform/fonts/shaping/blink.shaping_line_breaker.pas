{ blink.shaping_line_breaker - takes one line after the other from a shaped text.
  After Chromium 150's third_party/blink/renderer/platform/fonts/shaping/
  shaping_line_breaker.cc. Copyright 2017 The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  The text is shaped once as a whole. A line takes over the glyphs up to the last
  place where a break changes nothing; only what is between there and the end of
  the line is shaped again, and the same at its beginning. }
unit blink.shaping_line_breaker;

{$mode delphi}{$H+}

interface

uses blink.layout_unit, blink.font, blink.font_description, blink.shape_result, blink.harfbuzz_shaper,
  blink.text_break_iterator, blink.hyphenation;

type
  TShapeLineResult = record
    BreakOffset: LongInt;
    { nothing else is in the line, and they hang over its end }
    HasTrailingSpaces: Boolean;
    IsOverflow: Boolean;
    { it needs a hyphen at the end }
    IsHyphenated: Boolean;
  end;

  { whoever uses it says how to shape a part of the text. All positions count from the beginning of the text }
  TShapingLineBreaker = class
  protected type
    TBreakOpportunity = record
      Offset: LongInt;
      { where the spaces begin that may hang over the end of the line, or -1 }
      NonHangableRunEnd: LongInt;
      IsHyphenated: Boolean;
      class function Create(AnOffset, ARunEnd: LongInt; Hyphenated: Boolean): TBreakOpportunity; static;
    end;
  private type
    TEdgeOffset = record
      Offset: LongInt;
      HanKerning: Boolean;
    end;
  private
    FResult: TShapeResult;
    FBreakIterator: TLazyLineBreakIterator;
    FHyphenation: THyphenation;
    FFont: TFont;
    FLineStart: LongInt;
    FDontReshapeEndIfAtSpace, FNoResultIfOverflow, FIsAfterForcedBreak: Boolean;
    FTextSpacingTrim: TTextSpacingTrim;
    function CharacterAt(Offset: LongInt): WideChar; inline;
    function Flip(Value: TLayoutUnit): TLayoutUnit; inline;
    function PositionAt(Offset: LongInt): TLayoutUnit; inline;
    function IsAllSpaces(Start, End_: LongInt): Boolean;
    function FindNonHangableEnd(Candidate: LongInt): LongInt;
    function IsStartOfWrappedLine(Offset: LongInt): Boolean;
    function FirstSafeOffset(Start: LongInt): TEdgeOffset;
    function HyphenateWord(Offset, WordStart, WordEnd: LongInt; Backwards: Boolean): LongInt;
    function Hyphenate(Offset, Start: LongInt; Backwards: Boolean): TBreakOpportunity;
    function WithSpaces(BreakOffset: LongInt): TBreakOpportunity;
    procedure SetBreakOffset(const Opportunity: TBreakOpportunity; var Line: TShapeLineResult);
    function ShapeStart(Start: LongInt; const FirstSafe: TEdgeOffset; End_: LongInt): TShapeResult;
    function ShapeToEnd(Start: LongInt; LineStart: TShapeResult; FirstSafe: LongInt;
      var Line: TShapeLineResult): TShapeResultView;
    function ConcatShapeResults(Start, End_, FirstSafe, LastSafe: LongInt;
      LineStart, LineEnd: TShapeResult): TShapeResultView;
  protected
    { up to Offset and after Start; and from Offset on }
    function PreviousBreakOpportunity(Offset, Start: LongInt): TBreakOpportunity;
    function NextBreakOpportunity(Offset, Start, Limit: LongInt): TBreakOpportunity;
    function Shape(Start, End_: LongInt; const Options: TShapeOptions): TShapeResult; virtual; abstract;
  public
    { AHyphenation is nil if words are not to be divided }
    constructor Create(AResult: TShapeResult; ABreakIterator: TLazyLineBreakIterator; AHyphenation: THyphenation;
      AFont: TFont);
    { the line that begins at Start. nil only with NoResultIfOverflow }
    function ShapeLine(Start: LongInt; AvailableSpace: TLayoutUnit; out Line: TShapeLineResult): TShapeResultView;
    { one that is known to go to End_ }
    function ShapeLineAt(Start, End_: LongInt): TShapeResultView;
    { where the line begins, as this text may be only a part of it }
    property LineStart: LongInt read FLineStart write FLineStart;
    { a line that ends with a space needs no shaping, if nothing is done with the space }
    property DontReshapeEndIfAtSpace: Boolean read FDontReshapeEndIfAtSpace write FDontReshapeEndIfAtSpace;
    property NoResultIfOverflow: Boolean read FNoResultIfOverflow write FNoResultIfOverflow;
    property IsAfterForcedBreak: Boolean read FIsAfterForcedBreak write FIsAfterForcedBreak;
    property TextSpacingTrim: TTextSpacingTrim read FTextSpacingTrim write FTextSpacingTrim;
  end;

implementation

uses Math, base.strings.string_view, blink.text_direction, blink.character;

const
  kSoftHyphen = #$00AD;

function IsHangingSpace(C: WideChar): Boolean;
begin
  Result := IsBreakableSpace(C) or IsOtherSpaceSeparator(Ord(C));
end;

class function TShapingLineBreaker.TBreakOpportunity.Create(AnOffset, ARunEnd: LongInt;
  Hyphenated: Boolean): TBreakOpportunity;
begin
  Result.Offset := AnOffset;
  Result.NonHangableRunEnd := ARunEnd;
  Result.IsHyphenated := Hyphenated;
end;

constructor TShapingLineBreaker.Create(AResult: TShapeResult; ABreakIterator: TLazyLineBreakIterator;
  AHyphenation: THyphenation; AFont: TFont);
begin
  inherited Create;
  FResult := AResult;
  FBreakIterator := ABreakIterator;
  FHyphenation := AHyphenation;
  FFont := AFont;
end;

function TShapingLineBreaker.CharacterAt(Offset: LongInt): WideChar;
begin
  Result := PWideChar(Pointer(FBreakIterator.Text))[Offset];
end;

function TShapingLineBreaker.Flip(Value: TLayoutUnit): TLayoutUnit;
begin
  if FResult.IsLtr then Result := Value else Result := -Value;
end;

function TShapingLineBreaker.PositionAt(Offset: LongInt): TLayoutUnit;
begin
  Result := FResult.CachedPositionForOffset(Offset - FResult.StartIndex);
end;

function TShapingLineBreaker.IsAllSpaces(Start, End_: LongInt): Boolean;
var I: LongInt;
begin
  for I := Start to End_ - 1 do
    if not IsHangingSpace(CharacterAt(I)) then
      Exit(False);
  Result := True;
end;

{ where the spaces around Candidate begin }
function TShapingLineBreaker.FindNonHangableEnd(Candidate: LongInt): LongInt;
begin
  Assert(IsHangingSpace(CharacterAt(Candidate)));
  Result := Candidate;
  while (Result > 0) and IsHangingSpace(CharacterAt(Result - 1)) do
    Dec(Result);
end;

function TShapingLineBreaker.IsStartOfWrappedLine(Offset: LongInt): Boolean;
begin
  Result := (Offset <> 0) and (Offset = FLineStart) and not FIsAfterForcedBreak;
end;

function TShapingLineBreaker.FirstSafeOffset(Start: LongInt): TEdgeOffset;
begin
  Result.HanKerning := False;
  Result.Offset := Start;
  if not IsStartOfWrappedLine(Start) then
    Exit;
  { an opening bracket at the beginning of a line is only half as wide }
  if ShouldTrimStartOfWrappedLine(FTextSpacingTrim) and MaybeHanKerningOpen(Ord(CharacterAt(Start))) then
  begin
    Result.HanKerning := True;
    Inc(Result.Offset);
    if Result.Offset >= FResult.EndIndex then
      Exit;
  end;
  Result.Offset := FResult.CachedNextSafeToBreakOffset(Result.Offset);
end;

{ how many characters go before the hyphen, or 0 }
function TShapingLineBreaker.HyphenateWord(Offset, WordStart, WordEnd: LongInt; Backwards: Boolean): LongInt;
var Size: LongInt; Word_: TStringView16;
begin
  Result := 0;
  Size := WordEnd - WordStart;
  if Size < FHyphenation.MinWordLength then
    Exit;
  Word_ := SV(PWideChar(Pointer(FBreakIterator.Text)) + WordStart, Size);
  Dec(Offset, WordStart);
  if Backwards then
  begin
    if Offset >= FHyphenation.MinPrefixLength then
      Result := FHyphenation.LastHyphenLocation(Word_, Offset + 1);
  end
  else if Size - Offset >= FHyphenation.MinSuffixLength then
    Result := FHyphenation.FirstHyphenLocation(Word_, Max(Offset - 1, 0));
end;

{ the last place up to Offset, or the first one from there on }
function TShapingLineBreaker.Hyphenate(Offset, Start: LongInt; Backwards: Boolean): TBreakOpportunity;
var WordStart, WordEnd, Previous, Size, Prefix: LongInt; MayHyphenate: Boolean;
begin
  WordEnd := FBreakIterator.NextBreakOpportunity(Offset);
  if (WordEnd <> Offset) and IsHangingSpace(CharacterAt(WordEnd - 1)) then
    WordEnd := Max(Offset, FindNonHangableEnd(WordEnd - 1));
  if WordEnd = Offset then
    Exit(TBreakOpportunity.Create(WordEnd, -1, False));
  Previous := FBreakIterator.PreviousBreakOpportunity(Offset, Start);
  WordStart := Previous;
  Size := Length(FBreakIterator.Text);
  while (WordStart < Size) and IsBreakableSpace(CharacterAt(WordStart)) do
    Inc(WordStart);
  if Offset >= WordStart then
  begin
    { the last word of a paragraph stays whole, unless it is alone or doesn't fit in a line }
    MayHyphenate := (Previous <= Start) or not IsAllSpaces(WordEnd, Size) or IsAllSpaces(0, Previous);
    if MayHyphenate then
    begin
      Prefix := HyphenateWord(Offset, WordStart, WordEnd, Backwards);
      if Prefix <> 0 then
        Exit(TBreakOpportunity.Create(WordStart + Prefix, -1, True));
    end;
  end;
  if Backwards then
    Result := TBreakOpportunity.Create(Previous, -1, False)
  else
    Result := TBreakOpportunity.Create(WordEnd, -1, False);
end;

function TShapingLineBreaker.WithSpaces(BreakOffset: LongInt): TBreakOpportunity;
begin
  Result := TBreakOpportunity.Create(BreakOffset, -1, False);
  if (BreakOffset > 0) and IsHangingSpace(CharacterAt(BreakOffset - 1)) then
    Result.NonHangableRunEnd := FindNonHangableEnd(BreakOffset - 1);
end;

function TShapingLineBreaker.PreviousBreakOpportunity(Offset, Start: LongInt): TBreakOpportunity;
begin
  if FHyphenation <> nil then
    Exit(Hyphenate(Offset, Start, True));
  Result := WithSpaces(FBreakIterator.PreviousBreakOpportunity(Offset, Start));
end;

function TShapingLineBreaker.NextBreakOpportunity(Offset, Start, Limit: LongInt): TBreakOpportunity;
begin
  if FHyphenation <> nil then
    Exit(Hyphenate(Offset, Start, False));
  Result := WithSpaces(FBreakIterator.NextBreakOpportunity(Offset, Limit));
end;

procedure TShapingLineBreaker.SetBreakOffset(const Opportunity: TBreakOpportunity; var Line: TShapeLineResult);
begin
  Line.BreakOffset := Opportunity.Offset;
  Line.IsHyphenated := Opportunity.IsHyphenated or (CharacterAt(Opportunity.Offset - 1) = kSoftHyphen);
end;

function TShapingLineBreaker.ShapeStart(Start: LongInt; const FirstSafe: TEdgeOffset; End_: LongInt): TShapeResult;
var Options: TShapeOptions;
begin
  Options := TShapeOptions.None;
  Options.IsLineStart := True;
  Options.HanKerningStart := FirstSafe.HanKerning;
  Result := Shape(Start, End_, Options);
end;

{
   ShapeLine, with break opportunities at the blanks and the space that there is up
   to here:                                   v
     |This is a test with |some spaces and wo|rds
   FResult has all of it. CandidateBreak is the character at that place. From there
   it goes back to the place where a line may end, in front of "wo". Between the last
   place where the glyphs can be cut apart and the end of the line, they are shaped
   again; if that makes the line too wide, it goes back once more.
}
function TShapingLineBreaker.ShapeLine(Start: LongInt; AvailableSpace: TLayoutUnit;
  out Line: TShapeLineResult): TShapeResultView;
var
  RangeStart, RangeEnd, CandidateBreak, AdjustedBreak, LastSafe: LongInt;
  StartPosition, EndPosition, OldWidth, Diff: TLayoutUnit;
  LineStartResult, LineEndResult: TShapeResult;
  FirstSafe: TEdgeOffset;
  Break_, PreviousBreak: TBreakOpportunity;
  Options: TShapeOptions;
  IsBreakAfterAnySpace, ReshapeLineEnd: Boolean;
begin
  RangeStart := FResult.StartIndex;
  RangeEnd := FResult.EndIndex;
  Assert((Start >= RangeStart) and (Start < RangeEnd));
  Line := Default(TShapeLineResult);

  { often all of it fits }
  if (Start = RangeStart) and (AvailableSpace >= FResult.SnappedWidth)
    and not (IsStartOfWrappedLine(Start) and ShouldTrimStartOfWrappedLine(FTextSpacingTrim))
    and FResult.IsStartSafeToBreak then
  begin
    SetBreakOffset(TBreakOpportunity.Create(RangeEnd, -1, False), Line);
    Exit(TShapeResultView.Create(FResult));
  end;
  FResult.EnsurePositionData;
  StartPosition := PositionAt(Start);

  { the beginning of the line }
  LineStartResult := nil;
  FirstSafe := FirstSafeOffset(Start);
  if FirstSafe.Offset <> Start then
  begin
    LineStartResult := ShapeStart(Start, FirstSafe, FirstSafe.Offset);
    OldWidth := Flip(PositionAt(FirstSafe.Offset) - StartPosition);
    Diff := OldWidth - LineStartResult.SnappedWidth;
    AvailableSpace := AvailableSpace + Diff;
    if AvailableSpace < LayoutUnit(0) then
      AvailableSpace := LayoutUnit(0);
  end;

  EndPosition := StartPosition + Flip(AvailableSpace);
  CandidateBreak := FResult.CachedOffsetForPosition(EndPosition) + RangeStart;
  { the space after it doesn't count at the end of a line }
  if (CandidateBreak < RangeEnd) and FResult.HasAutoSpacingAfter(CandidateBreak) then
    CandidateBreak := FResult.AdjustOffsetForAutoSpacing(FFont.TextAutoSpaceInlineSize, CandidateBreak,
      EndPosition.ToFloat);

  LastSafe := 0;
  LineEndResult := nil;
  { a closing bracket that is only half as wide may still fit }
  if (CandidateBreak < RangeEnd) and ShouldTrimEnd(FTextSpacingTrim)
    and MaybeHanKerningClose(Ord(CharacterAt(CandidateBreak))) then
  begin
    AdjustedBreak := CandidateBreak + 1;
    if FBreakIterator.IsBreakable(AdjustedBreak) then
    begin
      LastSafe := FResult.CachedPreviousSafeToBreakOffset(CandidateBreak);
      Options := TShapeOptions.None;
      Options.HanKerningEnd := True;
      LineEndResult := Shape(LastSafe, AdjustedBreak, Options);
      if Flip(PositionAt(LastSafe) - StartPosition).ToFloat + LineEndResult.Width <= AvailableSpace.ToFloat then
        CandidateBreak := AdjustedBreak
      else
        LineEndResult := nil;
    end;
  end;

  if CandidateBreak >= RangeEnd then
    Exit(ShapeToEnd(Start, LineStartResult, FirstSafe.Offset, Line));

  { too much letter-spacing below 0 can bring it before Start }
  CandidateBreak := Max(CandidateBreak, Start);

  IsBreakAfterAnySpace := FBreakIterator.BreakSpace = kAfterEverySpace;
  if not IsHangingSpace(CharacterAt(CandidateBreak)) or IsBreakAfterAnySpace then
  begin
    Break_ := PreviousBreakOpportunity(CandidateBreak, Start);
    Line.IsOverflow := Break_.Offset <= Start;
    if Line.IsOverflow then
    begin
      if FNoResultIfOverflow then
        Exit(nil);
      { nothing fits: the first place, even though it is too far }
      Break_ := NextBreakOpportunity(Max(CandidateBreak, Start + 1), Start, RangeEnd);
    end;
  end
  else
  begin
    { spaces hang over the end }
    Break_ := NextBreakOpportunity(Max(CandidateBreak, Start + 1), Start, RangeEnd);
    { but only if they go on up to there; a no-break space can come after them }
    if (Break_.Offset > CandidateBreak)
      and ((Break_.NonHangableRunEnd < 0) or (Break_.NonHangableRunEnd > CandidateBreak)) then
    begin
      PreviousBreak := PreviousBreakOpportunity(CandidateBreak, Start);
      if PreviousBreak.Offset > Start then
        Break_ := PreviousBreak
      else
      begin
        Line.IsOverflow := True;
        if FNoResultIfOverflow then
          Exit(nil);
      end;
    end;
    { the line has only spaces }
    if (Break_.NonHangableRunEnd >= 0) and (Break_.NonHangableRunEnd <= Start) then
    begin
      Line.HasTrailingSpaces := True;
      Line.BreakOffset := Min(RangeEnd, Break_.Offset);
      Line.IsHyphenated := False;
      Exit(TShapeResultView.Create(FResult, Start, Line.BreakOffset));
    end;
  end;

  ReshapeLineEnd := LineEndResult = nil;
  if Break_.Offset >= RangeEnd then
  begin
    { there is no place before the end }
    if Line.IsOverflow then
      Exit(ShapeToEnd(Start, LineStartResult, FirstSafe.Offset, Line));
    SetBreakOffset(TBreakOpportunity.Create(RangeEnd, -1, False), Line);
    Break_.Offset := RangeEnd;
    ReshapeLineEnd := False;
    if Break_.NonHangableRunEnd > RangeEnd then
      Break_.NonHangableRunEnd := -1;
    if IsHangingSpace(CharacterAt(RangeEnd - 1)) then
      Break_.NonHangableRunEnd := FindNonHangableEnd(RangeEnd - 1);
  end;
  if FDontReshapeEndIfAtSpace and ReshapeLineEnd then
    ReshapeLineEnd := not IsHangingSpace(CharacterAt(Break_.Offset - 1));
  { the spaces are not in the line }
  if not IsBreakAfterAnySpace and (Break_.NonHangableRunEnd >= 0) then
    Break_.Offset := Max(Start + 1, Break_.NonHangableRunEnd);
  Assert((Break_.Offset > Start) and (Break_.Offset <= RangeEnd));

  { the line ends before the first safe place }
  if FirstSafe.Offset >= Break_.Offset then
  begin
    SetBreakOffset(Break_, Line);
    Exit(TShapeResultView.Create(ShapeStart(Start, FirstSafe, Break_.Offset)));
  end;

  if ReshapeLineEnd then
    repeat
      if not IsBreakAfterAnySpace and (Break_.NonHangableRunEnd >= 0) then
        Break_.Offset := Max(Start + 1, Break_.NonHangableRunEnd);
      LastSafe := FResult.CachedPreviousSafeToBreakOffset(Break_.Offset);
      if LastSafe = Break_.Offset then
        Break;
      { all of it must be shaped again }
      if LastSafe < FirstSafe.Offset then
      begin
        LastSafe := Start;
        LineStartResult := nil;
      end;
      LineEndResult := Shape(LastSafe, Break_.Offset, TShapeOptions.None);
      if Line.IsOverflow or (LineEndResult.Width <= Flip(EndPosition - PositionAt(LastSafe)).ToFloat) then
        Break;
      { it became wider }
      LineEndResult := nil;
      Break_ := PreviousBreakOpportunity(Break_.Offset - 1, Start);
      if Break_.Offset > Start then
        Continue;
      Line.IsOverflow := True;
      Break_ := PreviousBreakOpportunity(CandidateBreak, Start);
      if Break_.Offset <= Start then
      begin
        Break_ := NextBreakOpportunity(Max(CandidateBreak, Start + 1), Start, RangeEnd);
        if Break_.Offset >= RangeEnd then
          Exit(ShapeToEnd(Start, LineStartResult, FirstSafe.Offset, Line));
      end;
    until False;
  if LineEndResult = nil then
  begin
    LastSafe := Break_.Offset;
    { the space between two scripts is not at the end of a line }
    if FResult.HasAutoSpacingBefore(LastSafe) then
    begin
      LastSafe := FResult.CachedPreviousSafeToBreakOffset(LastSafe - 1);
      LineEndResult := FResult.UnapplyAutoSpacing(FFont.TextAutoSpaceInlineSize, LastSafe, Break_.Offset);
    end;
  end;
  Assert((Break_.Offset > Start) and (Break_.Offset <= RangeEnd) and (Break_.Offset >= LastSafe));
  SetBreakOffset(Break_, Line);
  Result := ConcatShapeResults(Start, Break_.Offset, FirstSafe.Offset, LastSafe, LineStartResult, LineEndResult);
end;

function TShapingLineBreaker.ConcatShapeResults(Start, End_, FirstSafe, LastSafe: LongInt;
  LineStart, LineEnd: TShapeResult): TShapeResultView;
var Segments: array[0..2] of TShapeResultSegment; Count: LongInt;
begin
  Count := 0;
  if LineStart <> nil then
  begin
    Segments[Count] := TShapeResultSegment.Create(LineStart);
    Inc(Count);
  end;
  if LastSafe > FirstSafe then
  begin
    Segments[Count] := TShapeResultSegment.Create(FResult, FirstSafe, LastSafe);
    Inc(Count);
  end;
  if LineEnd <> nil then
  begin
    Segments[Count] := TShapeResultSegment.Create(LineEnd, LastSafe);
    Inc(Count);
  end;
  Result := TShapeResultView.Create(Slice(Segments, Count));
  Assert(Result.NumCharacters = End_ - Start);
end;

function TShapingLineBreaker.ShapeToEnd(Start: LongInt; LineStart: TShapeResult; FirstSafe: LongInt;
  var Line: TShapeLineResult): TShapeResultView;
var RangeEnd: LongInt;
begin
  RangeEnd := FResult.EndIndex;
  SetBreakOffset(TBreakOpportunity.Create(RangeEnd, -1, False), Line);
  if LineStart = nil then
  begin
    if Start = FResult.StartIndex then
      Exit(TShapeResultView.Create(FResult));
    Exit(TShapeResultView.Create(FResult, Start, RangeEnd));
  end;
  if FirstSafe >= RangeEnd then
    Exit(TShapeResultView.Create(LineStart, Start, RangeEnd));
  Result := TShapeResultView.Create([TShapeResultSegment.Create(LineStart),
    TShapeResultSegment.Create(FResult, FirstSafe, RangeEnd)]);
end;

function TShapingLineBreaker.ShapeLineAt(Start, End_: LongInt): TShapeResultView;
var FirstSafe: TEdgeOffset; LastSafe: LongInt; LineStartResult, LineEndResult: TShapeResult;
begin
  Assert(End_ > Start);
  FResult.EnsurePositionData;
  FirstSafe := FirstSafeOffset(Start);
  LineStartResult := nil;
  if FirstSafe.Offset <> Start then
  begin
    if FirstSafe.Offset >= End_ then
      Exit(TShapeResultView.Create(ShapeStart(Start, FirstSafe, End_)));
    LineStartResult := ShapeStart(Start, FirstSafe, FirstSafe.Offset);
  end;
  LineEndResult := nil;
  LastSafe := End_;
  if not (FDontReshapeEndIfAtSpace and IsHangingSpace(CharacterAt(End_ - 1))) then
  begin
    LastSafe := FResult.CachedPreviousSafeToBreakOffset(End_);
    if LastSafe <> End_ then
      LineEndResult := Shape(LastSafe, End_, TShapeOptions.None);
  end;
  Result := ConcatShapeResults(Start, End_, FirstSafe.Offset, LastSafe, LineStartResult, LineEndResult);
end;

end.
