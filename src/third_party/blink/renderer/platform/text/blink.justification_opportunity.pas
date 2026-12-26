{ blink.justification_opportunity - where text-align: justify may put more room.
  After Chromium 150's third_party/blink/renderer/platform/text/
  justification_opportunity.cc and text_justify.h. Copyright 2017, 2025 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

  What is different here:
  - There is no version for strings of 8 bits: what it leaves out can't be in
    them. }
unit blink.justification_opportunity;

{$mode delphi}{$H+}{$pointermath on}

interface

uses base.strings.string_view, blink.text_direction;

type
  TTextJustify = (kJustifyAuto, kJustifyNone, kJustifyInterWord, kJustifyInterCharacter);

  { goes from character to character. It knows nothing of the ends of a line }
  TJustificationContext = record
  private type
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
  Result.FIsAfterOpportunity := True;
end;

procedure TJustificationContext.CheckOpportunity(Method: TTextJustify; C: LongInt; out Before, After: Boolean);
var Kind, Previous: TPreviousType;
begin
  Before := False;
  After := False;
  if IsDefaultIgnorable(C) then
    Exit;
  Kind := kNormal;
  if C = kObjectReplacementCharacter then
    Kind := kAtomicInline
  else if IsCursiveScript(C) then
    Kind := kCursive;
  Previous := FPreviousType;
  FPreviousType := Kind;
  case Method of
    kJustifyNone:
      FIsAfterOpportunity := False;
    kJustifyInterCharacter:
      if Kind <> kNormal then
      begin
        Before := not FIsAfterOpportunity and (Previous <> Kind);
        FIsAfterOpportunity := False;
      end
      else
      begin
        Before := not FIsAfterOpportunity;
        After := True;
        FIsAfterOpportunity := True;
      end;
    kJustifyInterWord:
      begin
        After := TreatAsSpace(C);
        FIsAfterOpportunity := After;
      end;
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
  if Direction = TTextDirection.kLtr then
  begin
    I := 0;
    while (I <> kTextBreakDone) and (I < Text.Len) do
    begin
      Inc(Result, CountOpportunity(Method, CodePointAt(Text, I)));
      I := It.Next;
    end;
  end
  else
  begin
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
