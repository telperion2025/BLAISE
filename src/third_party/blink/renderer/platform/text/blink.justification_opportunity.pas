{ blink.justification_opportunity - where text-align: justify may put more room.
  After Chromium 150's third_party/blink/renderer/platform/text/
  justification_opportunity.cc and text_justify.h. Copyright 2017, 2025 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - There is no version for strings of 8 bits: what it leaves out can't be in
    them. }
unit blink.justification_opportunity;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses base.strings.string_view, blink.text_direction;

type
  TTextJustify = (kJustifyAuto, kJustifyNone, kJustifyInterWord, kJustifyInterCharacter);

  { goes from character to character. It knows nothing of the ends of a line }
  TJustificationContext = record
  private type
    { what the last character was decides whether there is room between it and
      the next }
    TPreviousType = (kNormal, kAtomicInline, kCursive);
  private
    FPreviousType: TPreviousType;
    FIsAfterOpportunity: Boolean;
  public
    class function Create: TJustificationContext; static;
    { whether there may be room before C, and after it }
    procedure CheckOpportunity(Method: TTextJustify; C: LongInt; out Before, After: Boolean);
    function CountOpportunity(Method: TTextJustify; C: LongInt): LongInt;
    function CountOpportunities(Method: TTextJustify; const Text: TStringView16; Direction: TTextDirection): LongInt;
    { there is room before the next character already }
    property IsAfterOpportunity: Boolean read FIsAfterOpportunity write FIsAfterOpportunity;
  end;

implementation

uses blink.string_functions, blink.character, blink.character_break_iterator;

class function TJustificationContext.Create: TJustificationContext;
begin
  Result.FPreviousType := kNormal;
  { there is no room before the first character }
  Result.FIsAfterOpportunity := True;
end;

procedure TJustificationContext.CheckOpportunity(Method: TTextJustify; C: LongInt; out Before, After: Boolean);
var Kind, Previous: TPreviousType;
begin
  Before := False;
  After := False;
  { what cannot be seen changes nothing }
  if IsDefaultIgnorable(C) then
    Exit;
  Kind := kNormal;
  { an image or a box within the text }
  if C = kObjectReplacementCharacter then
    Kind := kAtomicInline
  { Arabic letters hang together and must not be pulled apart }
  else if IsCursiveScript(C) then
    Kind := kCursive;
  Previous := FPreviousType;
  FPreviousType := Kind;
  case Method of
    kJustifyNone:
      FIsAfterOpportunity := False;
    { room between all letters }
    kJustifyInterCharacter:
      if Kind <> kNormal then
      begin
        { only once between two different kinds }
        Before := not FIsAfterOpportunity and (Previous <> Kind);
        FIsAfterOpportunity := False;
      end
      else
      begin
        { not twice at the same place }
        Before := not FIsAfterOpportunity;
        After := True;
        FIsAfterOpportunity := True;
      end;
    { only at spaces }
    kJustifyInterWord:
      begin
        After := TreatAsSpace(C);
        FIsAfterOpportunity := After;
      end;
  { auto: at spaces, and around each Chinese or Japanese character }
  else
    if TreatAsSpace(C) then
      After := True
    else if IsCjkIdeographOrSymbol(C) then
    begin
      Before := not FIsAfterOpportunity;
      After := True;
    end;
    FIsAfterOpportunity := After;
  end;
end;

function TJustificationContext.CountOpportunity(Method: TTextJustify; C: LongInt): LongInt;
var Before, After: Boolean;
{ how many, for the measure of all room in a line }
begin
  CheckOpportunity(Method, C, Before, After);
  Result := Ord(Before) + Ord(After);
end;

function TJustificationContext.CountOpportunities(Method: TTextJustify; const Text: TStringView16;
  Direction: TTextDirection): LongInt;
var
  It: TCharacterBreakIterator;
  I: LongInt;
begin
  Result := 0;
  if Text.Len = 0 then
    Exit;
  It := TCharacterBreakIterator.Create(Text);
  { what the eye sees first comes first }
  if Direction = TTextDirection.kLtr then
  begin
    I := 0;
    { one step is one character as readers see it }
    while (I <> kTextBreakDone) and (I < Text.Len) do
    begin
      Inc(Result, CountOpportunity(Method, CodePointAt(Text, I)));
      I := It.Next;
    end;
  end
  else
  begin
    { from the end to the beginning }
    I := It.Preceding(Text.Len);
    while I <> kTextBreakDone do
    begin
      Inc(Result, CountOpportunity(Method, CodePointAt(Text, I)));
      I := It.Preceding(I);
    end;
  end;
  It.Done;
end;

end.
