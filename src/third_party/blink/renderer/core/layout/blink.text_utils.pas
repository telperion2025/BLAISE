{ blink.text_utils - how long a text is on one line. After Chromium 150's
  third_party/blink/renderer/core/layout/text_utils.* and
  platform/fonts/plain_text_node.*. Copyright 2021-2025 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Always word by word, even if the font moves letters nearer to a space.
  - A word that runs both ways is measured in the way that it begins. }
unit blink.text_utils;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.computed_style;

{ in pixels, with letter-spacing and word-spacing }
function ComputeTextWidth(const Text: UnicodeString; Style: TComputedStyle): Single;

implementation

uses
  blink.text_direction, blink.character, blink.font, blink.font_description, blink.harfbuzz_shaper, blink.shape_result,
  blink.shape_result_spacing;

function ComputeTextWidth(const Text: UnicodeString; Style: TComputedStyle): Single;
var
  Normalized, OneWord: UnicodeString;
  Direction, WordDirection: TTextDirection;
  Spacing: TShapeResultSpacing;
  Shaped: TShapeResult;
  First, Next: LongInt;
  IsVertical: Boolean;
begin
  Result := 0;
  if Text = '' then Exit;
  { tabs and line feeds become spaces, but a no-break space stays as it is }
  Normalized := Text;
  UniqueString(Normalized);
  for First := 1 to Length(Normalized) do
    if TreatAsSpace(Ord(Normalized[First])) and (Ord(Normalized[First]) <> $A0) then Normalized[First] := #32;
  { the first strong letter says which way the text runs }
  if not BaseDirectionForString(Text, Direction) then Direction := TTextDirection.kLtr;
  Spacing := TShapeResultSpacing.Create(Normalized);
  Spacing.SetSpacing(Style.Font.Description^);
  IsVertical := Style.Font.Description.Orientation <> kFontHorizontal;
  First := 1;
  { a word or a single space at a time, since shaped words are kept }
  while First <= Length(Normalized) do
  begin
    Next := First + 1;
    if Normalized[First] <> #32 then
      while (Next <= Length(Normalized)) and (Normalized[Next] <> #32) do Inc(Next);
    OneWord := Copy(Normalized, First, Next - First);
    { digits and signs take the direction of the whole text }
    if not BaseDirectionForString(OneWord, WordDirection) then WordDirection := Direction;
    Shaped := THarfBuzzShaper.Create(OneWord, IsVertical).Shape(Style.Font, WordDirection);
    { the spacing needs to know where in the text the word is }
    if Spacing.HasSpacing then Shaped.ApplySpacing(Spacing, First - 1);
    Result := Result + Shaped.Width;
    First := Next;
  end;
end;

end.
