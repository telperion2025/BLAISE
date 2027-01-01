{ harfbuzz.fallback - puts accents on their letters by their shapes if the font
  doesn't say where they go, and gives spaces their widths. After HarfBuzz
  d639197ed529's src/hb-ot-shape-fallback.cc, which Chromium 150 has. Copyright
  2011-2012 Google, Inc. Pascal version copyright (c) 2026 Andrew Christison. MIT
  licence, see licences/harfbuzz.txt.

  What is different here:
  - Kerning by a function of the caller's is left out, as Blink has none. }
unit harfbuzz.fallback;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.buffer, harfbuzz.layout, harfbuzz.shaper;

const
  { a combining class: under the letter, but not touching it }
  kHbBelow = 220;

{ while the glyphs are still characters }
procedure HbFallbackRecategorizeMarks(Buffer: THarfBuzzBuffer);
procedure HbFallbackMarkPosition(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer;
  AdjustOffsetsWhenZeroing: Boolean);
procedure HbFallbackSpaces(Font: THbFont; Buffer: THarfBuzzBuffer);

implementation

uses harfbuzz.unicode;

const
  { combining classes that say where a mark goes }
  kAttachedBelowLeft = 200;
  kAttachedBelow = 202;
  kAttachedAbove = 214;
  kAttachedAboveRight = 216;
  kBelowLeft = 218;
  kBelow = kHbBelow;
  kBelowRight = 222;
  { above, and joined to it or not }
  kAboveLeft = 228;
  kAbove = 230;
  kAboveRight = 232;
  kDoubleBelow = 233;
  kDoubleAbove = 234;
  { a category }
  kNonSpacingMark = 6;

{ for scripts whose classes only say in which order marks come }
function Recategorize(U: LongWord; CombiningClass: Byte): Byte;
begin
  { these classes say where the mark goes already }
  if CombiningClass >= 200 then Exit(CombiningClass);
  { Thai and Lao, where the classes say too little }
  if U and not $FF = $0E00 then
  begin
    if CombiningClass = 0 then
      case U of
        $0E31, $0E34..$0E37, $0E47, $0E4C..$0E4E: Exit(kAboveRight);
        $0EB1, $0EB4..$0EB7, $0EBB, $0ECC, $0ECD: Exit(kAbove);
        $0EBC: Exit(kBelow);
      end
    else if U = $0E3A then Exit(kBelowRight);
  end;
  { the numbers are those that ModifiedCombiningClass gives }
  case CombiningClass of
    { Hebrew vowels and meteg }
    15..25: Result := kBelow;
    13: Result := kAttachedAbove; { rafe }
    10: Result := kAboveRight; { shin dot }
    11, 14: Result := kAboveLeft; { sin dot, holam }
    26: Result := kAbove; { varika }
    { Arabic and Syriac }
    27..29, 31, 32, 34..36: Result := kAbove;
    30, 33: Result := kBelow; { kasratan, kasra }
    { Thai and Lao }
    3: Result := kBelowRight;
    107: Result := kAboveRight;
    118: Result := kBelow;
    122: Result := kAbove;
    { Tibetan }
    129, 131: Result := kBelow;
    { all other marks stay where they are }
    132: Result := kAbove;
  else
    Result := CombiningClass;
  end;
end;

{ fonts without rules for marks get simple places for them }
procedure HbFallbackRecategorizeMarks(Buffer: THarfBuzzBuffer);
var I: LongInt;
begin
  for I := 0 to Buffer.Len - 1 do
    with Buffer.Info[I] do
      if Category = kNonSpacingMark then SetCombiningClass(Recategorize(Codepoint, CombiningClass));
end;

{ marks take no place }
procedure ZeroMarkAdvances(Buffer: THarfBuzzBuffer; Start, End_: LongInt; AdjustOffsets: Boolean);
var I: LongInt;
begin
  for I := Start to End_ - 1 do
    if Buffer.Info[I].Category = kNonSpacingMark then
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

{ Base grows by the mark, so that the next one goes further away }
procedure PositionMark(Font: THbFont; Buffer: THarfBuzzBuffer; var Base: THbGlyphExtents; I: LongInt;
  CombiningClass: Byte);
var Mark: THbGlyphExtents; Gap, Correction: LongInt; P: PHbGlyphPosition; Kind: Byte;
begin
  if not Font.GlyphExtents(Buffer.Info[I].Codepoint, Mark) then Exit;
  { some room between the letter and the mark }
  Gap := Font.YScale div 16;
  P := @Buffer.Pos[I];
  P.XOffset := 0;
  P.YOffset := 0;
  Kind := CombiningClass;
  { a double mark goes on the border between two letters, if they are beside each other }
  if (Kind in [kDoubleBelow, kDoubleAbove]) and not (Buffer.Direction in [kHbLtr, kHbRtl]) then Kind := kAbove;
  case Kind of
    kDoubleBelow, kDoubleAbove:
    begin
      P.XOffset := Base.XBearing - Mark.Width div 2 - Mark.XBearing;
      if Buffer.Direction = kHbLtr then Inc(P.XOffset, Base.Width);
    end;
    kAttachedBelowLeft, kBelowLeft, kAboveLeft: P.XOffset := Base.XBearing - Mark.XBearing;
    kAttachedAboveRight, kBelowRight, kAboveRight:
      P.XOffset := Base.XBearing + Base.Width - Mark.Width - Mark.XBearing;
  else
    { in the middle }
    P.XOffset := Base.XBearing + (Base.Width - Mark.Width) div 2 - Mark.XBearing;
  end;
  case CombiningClass of
    kDoubleBelow, kBelowLeft, kBelow, kBelowRight, kAttachedBelowLeft, kAttachedBelow:
    begin
      { heights go down, so they are negative }
      if not (CombiningClass in [kAttachedBelowLeft, kAttachedBelow]) then Dec(Base.Height, Gap);
      P.YOffset := Base.YBearing + Base.Height - Mark.YBearing;
      { never up }
      if (Gap > 0) = (P.YOffset > 0) then
      begin
        Dec(Base.Height, P.YOffset);
        P.YOffset := 0;
      end;
      { the next mark goes below this one }
      Inc(Base.Height, Mark.Height);
    end;
    kDoubleAbove, kAboveLeft, kAbove, kAboveRight, kAttachedAbove, kAttachedAboveRight:
    begin
      { those that touch the letter have no gap }
      if not (CombiningClass in [kAttachedAbove, kAttachedAboveRight]) then
      begin
        Inc(Base.YBearing, Gap);
        Dec(Base.Height, Gap);
      end;
      { the mark stands on what is there already }
      P.YOffset := Base.YBearing - (Mark.YBearing + Mark.Height);
      { down only half as far as it would have to }
      if (Gap > 0) <> (P.YOffset > 0) then
      begin
        Correction := -P.YOffset div 2;
        Inc(Base.YBearing, Correction);
        Dec(Base.Height, Correction);
        Inc(P.YOffset, Correction);
      end;
      { the next mark goes on top of this one }
      Dec(Base.YBearing, Mark.Height);
      Inc(Base.Height, Mark.Height);
    end;
  end;
end;

{ one letter and all its marks }
procedure PositionAroundBase(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer; Base, End_: LongInt;
  AdjustOffsets: Boolean);
var
  BaseExtents, Component, Cluster: THbGlyphExtents; I, Components, This, LastComponent, XOffset, YOffset: LongInt;
  LigId: LongWord; LastClass, ThisClass: LongInt; Horizontal: THbDirection; IsForward: Boolean;
begin
  { the marks only fit this letter }
  Buffer.UnsafeToBreak(Base, End_);
  { without its shape nothing can be put on it }
  if not Font.GlyphExtents(Buffer.Info[Base].Codepoint, BaseExtents) then
  begin
    ZeroMarkAdvances(Buffer, Base + 1, End_, AdjustOffsets);
    Exit;
  end;
  Inc(BaseExtents.YBearing, Buffer.Pos[Base].YOffset);
  { its advance is better than how wide it is }
  BaseExtents.XBearing := 0;
  BaseExtents.Width := Font.GlyphHAdvance(Buffer.Info[Base].Codepoint);
  LigId := Buffer.Info[Base].LigId;
  Components := Buffer.Info[Base].LigComponentCount;
  XOffset := 0;
  YOffset := 0;
  IsForward := HbIsForward(Buffer.Direction);
  { the pen has gone on by the letter, so that has to be taken back }
  if IsForward then
  begin
    Dec(XOffset, Buffer.Pos[Base].XAdvance);
    Dec(YOffset, Buffer.Pos[Base].YAdvance);
  end;
  Horizontal := Plan.Properties.Direction;
  { for vertical text the marks go by the direction of the script }
  if not HbIsHorizontal(Horizontal) then Horizontal := HbHorizontalDirection(Plan.Properties.Script);
  Component := BaseExtents;
  Cluster := BaseExtents;
  { the part of a ligature that the last mark was on }
  LastComponent := -1;
  LastClass := 255;
  { one mark after the other }
  for I := Base + 1 to End_ - 1 do
  begin
    { where it goes }
    ThisClass := Buffer.Info[I].CombiningClass;
    { not a mark, but something that can't be seen }
    if ThisClass = 0 then
    begin
      if IsForward then
      begin
        Dec(XOffset, Buffer.Pos[I].XAdvance);
        Dec(YOffset, Buffer.Pos[I].YAdvance);
      end
      else begin
        Inc(XOffset, Buffer.Pos[I].XAdvance);
        Inc(YOffset, Buffer.Pos[I].YAdvance);
      end;
      Continue;
    end;
    { each part of the ligature has marks of its own }
    if Components > 1 then
    begin
      { the part of a ligature that it belongs to }
      This := LongInt(Buffer.Info[I].LigComponent) - 1;
      { it says nothing of a part, so the last one is taken }
      if (LigId = 0) or (LigId <> Buffer.Info[I].LigId) or (This >= Components) then This := Components - 1;
      if LastComponent <> This then
      begin
        LastComponent := This;
        LastClass := 255;
        Component := BaseExtents;
        { all parts are taken to be as wide as each other }
        if Horizontal = kHbLtr then Inc(Component.XBearing, This * Component.Width div Components)
        else Inc(Component.XBearing, (Components - 1 - This) * Component.Width div Components);
        Component.Width := Component.Width div Components;
      end;
    end;
    { marks of another class begin at the letter again }
    if LastClass <> ThisClass then
    begin
      LastClass := ThisClass;
      Cluster := Component;
    end;
    { this one has its place, and the next goes on from there }
    PositionMark(Font, Buffer, Cluster, I, ThisClass);
    Buffer.Pos[I].XAdvance := 0;
    Buffer.Pos[I].YAdvance := 0;
    { the mark goes back to its letter }
    Inc(Buffer.Pos[I].XOffset, XOffset);
    Inc(Buffer.Pos[I].YOffset, YOffset);
  end;
end;

{ what isn't seen gets no marks }
function IsInvisible(const Info: THbGlyphInfo): Boolean; inline;
begin
  Result := Info.IsHidden or Info.IsDefaultIgnorable;
end;

{ all letters of the text with their marks }
procedure HbFallbackMarkPosition(Plan: THbShapePlan; Font: THbFont; Buffer: THarfBuzzBuffer;
  AdjustOffsetsWhenZeroing: Boolean);

  { one cluster, which may have more than one letter }
  procedure Cluster(Start, End_: LongInt);
  var I, J: LongInt;
  begin
    { a letter alone }
    if End_ - Start < 2 then Exit;
    I := Start;
    while I < End_ do
    begin
      { a mark without a letter stays where it is }
      if Buffer.Info[I].IsUnicodeMark then
      begin
        Inc(I);
        Continue;
      end;
      J := I + 1;
      { all marks that follow it }
      while (J < End_) and (IsInvisible(Buffer.Info[J]) or Buffer.Info[J].IsUnicodeMark) do Inc(J);
      PositionAroundBase(Plan, Font, Buffer, I, J, AdjustOffsetsWhenZeroing);
      I := J;
    end;
  end;

var I, Start: LongInt;
begin
  Start := 0;
  { a cluster ends where the next letter begins }
  for I := 1 to Buffer.Len - 1 do
    if not Buffer.Info[I].IsUnicodeMark and not IsInvisible(Buffer.Info[I]) then
    begin
      Cluster(Start, I);
      Start := I;
    end;
  { the last one }
  Cluster(Start, Buffer.Len);
end;

{ spaces of all widths, made of the usual one }
procedure HbFallbackSpaces(Font: THbFont; Buffer: THarfBuzzBuffer);
var I, Width: LongInt; Horizontal: Boolean; Space: THbSpace; Glyph: LongWord; Digit: Byte;

  { only one of the two counts }
  procedure SetAdvance(X, Y: LongInt);
  begin
    if Horizontal then Buffer.Pos[I].XAdvance := X else Buffer.Pos[I].YAdvance := Y;
  end;

  { as wide as another glyph, such as a digit }
  procedure SetAdvanceOf(Glyph: LongWord);
  begin
    if Horizontal then Buffer.Pos[I].XAdvance := Font.GlyphHAdvance(Glyph)
    else Buffer.Pos[I].YAdvance := Font.GlyphVAdvance(Glyph);
  end;

begin
  { a space across, or down }
  Horizontal := HbIsHorizontal(Buffer.Direction);
  for I := 0 to Buffer.Len - 1 do
  begin
    { no space, or one that the font has made something else of }
    if not Buffer.Info[I].IsUnicodeSpace or Buffer.Info[I].Ligated then Continue;
    { the font has no space at all }
    if (Buffer.Invisible <> 0) and (Buffer.Info[I].Codepoint = Buffer.Invisible) then
      SetAdvance(Font.XScale div 4, -Font.YScale div 4);
    Space := Buffer.Info[I].SpaceFallback;
    case Space of
      kSpaceEm, kSpaceEm2, kSpaceEm3, kSpaceEm4, kSpaceEm5, kSpaceEm6, kSpaceEm16:
      begin
        { the number says which part of an em it is }
        Width := Ord(Space);
        SetAdvance((Font.XScale + Width div 2) div Width, -((Font.YScale + Width div 2) div Width));
      end;
      kSpace4Em18: SetAdvance(Int64(Font.XScale) * 4 div 18, -Int64(Font.YScale) * 4 div 18);
      kSpaceFigure:
        { as wide as a digit; the first that the font has will do }
        for Digit := Ord('0') to Ord('9') do
          if Font.NominalGlyph(Digit, Glyph) then
          begin
            SetAdvanceOf(Glyph);
            Break;
          end;
      kSpacePunctuation:
        { as wide as a full stop }
        if Font.NominalGlyph(Ord('.'), Glyph) or Font.NominalGlyph(Ord(','), Glyph) then SetAdvanceOf(Glyph);
      kSpaceNarrow:
        with Buffer.Pos[I] do
          if Horizontal then XAdvance := XAdvance div 2 else YAdvance := YAdvance div 2;
    end;
  end;
end;

end.
