{ blink.shape_result_spacing - the room that letter-spacing, word-spacing and
  text-align: justify put between letters. After Chromium 150's third_party/
  blink/renderer/platform/fonts/shaping/shape_result_spacing.cc and .h.
  Copyright 2016 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - TextRunLayoutUnit and InlineLayoutUnit, which have 16 bits after the point,
    are whole numbers that count 65536ths of a pixel. What the original does
    with them automatically is in the functions here. }
unit blink.shape_result_spacing;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}{$excessprecision off}

interface

uses base.strings.string_view, blink.layout_unit, blink.text_direction, blink.justification_opportunity,
  blink.font_description;

type
  { 65536ths of a pixel: of one letter, and of all of a text }
  TTextRunLayoutUnit = LongInt;
  TInlineLayoutUnit = Int64;

  TShapeResultSpacing = record
  private
    FText: UnicodeString;
    FLetterSpacing, FWordSpacing: TTextRunLayoutUnit;
    FExpansion: TInlineLayoutUnit;
    FExpansionPerOpportunity: TTextRunLayoutUnit;
    FOpportunities: LongInt;
    FContext, FCountContext: TJustificationContext;
    FHasSpacing, FIsLetterSpacingApplied, FIsWordSpacingApplied, FNormalizeSpace, FAllowTabs: Boolean;
    FAllowWordSpacingAnywhere, FAllowsTrailingExpansion: Boolean;
    function NextExpansion: TTextRunLayoutUnit;
    procedure FinalizeComputeExpansion(OpportunityBefore, OpportunityAfter: Boolean;
      out Before, After: TTextRunLayoutUnit);
    function GetLetterSpacing: TTextRunLayoutUnit;
    function GetWordSpacing: TTextRunLayoutUnit;
  public
    { no word-spacing at the very beginning, unless it is allowed anywhere }
    class function Create(const Text: UnicodeString; AllowWordSpacingAnywhere: Boolean = False): TShapeResultSpacing;
      static;
    { False: there is none }
    function SetSpacing(const Description: TFontDescription): Boolean; overload;
    function SetSpacing(LetterSpacing, WordSpacing: TTextRunLayoutUnit): Boolean; overload;
    { as a canvas does, for which a tab is a space too }
    procedure SetSpacing(const Description: TFontDescription; NormalizeSpace: Boolean); overload;

    { Expansion is given to all opportunities of what is counted between these two }
    procedure BeginExpansionSetup(Expansion: TInlineLayoutUnit; AllowsLeadingExpansion: Boolean = False;
      AllowsTrailingExpansion: Boolean = False);
    procedure CountOpportunities(Method: TTextJustify; const Text: TStringView16; Direction: TTextDirection);
    procedure CountOpportunity(Method: TTextJustify; C: WideChar);
    procedure EndExpansionSetup;
    function HasExpansion: Boolean; inline;

    { of the character at Index, counted from 0. Letters that hang together get none in between }
    function ComputeSpacing(Index: LongInt; IsCursive: Boolean = False): TTextRunLayoutUnit;
    procedure ComputeExpansion(Method: TTextJustify; Index: LongInt; out Before, After: TTextRunLayoutUnit);
    procedure ComputeExpansionOf(Method: TTextJustify; C: WideChar; out Before, After: TTextRunLayoutUnit);

    property Text: UnicodeString read FText;
    property LetterSpacing: TTextRunLayoutUnit read GetLetterSpacing;
    property WordSpacing: TTextRunLayoutUnit read GetWordSpacing;
    property HasSpacing: Boolean read FHasSpacing;
    property ExpansionOpportunityCount: LongInt read FOpportunities;
    { for tests }
    property IsLetterSpacingApplied: Boolean read FIsLetterSpacingApplied;
    property IsWordSpacingApplied: Boolean read FIsWordSpacingApplied;
  end;

{ to the nearest, and halves away from 0 }
function InlineUnitFromFloatRound(Value: Single): TInlineLayoutUnit;
function InlineUnitFromFloatCeil(Value: Single): TInlineLayoutUnit;
function TextRunUnitFromFloatRound(Value: Single): TTextRunLayoutUnit;
{ cut off }
function TextRunUnit(Value: Single): TTextRunLayoutUnit;
function TextRunUnitFromLayoutUnit(const Value: TLayoutUnit): TTextRunLayoutUnit;
function InlineUnitFromLayoutUnit(const Value: TLayoutUnit): TInlineLayoutUnit; inline;
function InlineUnitToFloat(Value: TInlineLayoutUnit): Single; inline;
function InlineUnitToLayoutUnitCeil(Value: TInlineLayoutUnit): TLayoutUnit;
function TextRunUnitAdd(A, B: TTextRunLayoutUnit): TTextRunLayoutUnit; inline;

implementation

uses base.numerics.clamped_math, blink.string_functions, blink.character;

{ the product is rounded to Single first, as in C }
function InlineUnitFromFloatRound(Value: Single): TInlineLayoutUnit;
begin
  Result := ClampRound(Single(Value * 65536));
end;

{ up to the next 65536th }
function InlineUnitFromFloatCeil(Value: Single): TInlineLayoutUnit;
var Scaled: Single;
begin
  Scaled := Value * 65536;
  Result := SaturatedInt64(Scaled);
  if Scaled > Result then
    Inc(Result);
end;

function TextRunUnitFromFloatRound(Value: Single): TTextRunLayoutUnit;
begin
  Result := SaturatedInt(InlineUnitFromFloatRound(Value));
end;

function TextRunUnit(Value: Single): TTextRunLayoutUnit;
begin
  Result := SaturatedInt(SaturatedInt64(Single(Value * 65536)));
end;

{ a layout unit is a 64th, so it has 1024 of these }
function TextRunUnitFromLayoutUnit(const Value: TLayoutUnit): TTextRunLayoutUnit;
begin
  Result := SaturatedInt(InlineUnitFromLayoutUnit(Value));
end;

function InlineUnitFromLayoutUnit(const Value: TLayoutUnit): TInlineLayoutUnit;
begin
  Result := Int64(Value.RawValue) * 1024;
end;

function InlineUnitToFloat(Value: TInlineLayoutUnit): Single;
begin
  Result := Single(Double(Value)) / 65536;
end;

{ up, so that the letters surely have room }
function InlineUnitToLayoutUnitCeil(Value: TInlineLayoutUnit): TLayoutUnit;
begin
  Result := TLayoutUnit.FromRawValueWithClamp(SarInt64(Value + 1023, 10));
end;

{ stays at the limit instead of running over }
function TextRunUnitAdd(A, B: TTextRunLayoutUnit): TTextRunLayoutUnit;
begin
  Result := SaturatedInt(Int64(A) + B);
end;

{ the text is needed later, as spacing depends on the characters }
class function TShapeResultSpacing.Create(const Text: UnicodeString; AllowWordSpacingAnywhere: Boolean):
  TShapeResultSpacing;
begin
  Result := Default(TShapeResultSpacing);
  Result.FText := Text;
  Result.FAllowWordSpacingAnywhere := AllowWordSpacingAnywhere;
  Result.FContext := TJustificationContext.Create;
end;

{ 0 as long as nothing was set }
function TShapeResultSpacing.GetLetterSpacing: TTextRunLayoutUnit;
begin
  if FHasSpacing then
    Result := FLetterSpacing
  else
    Result := 0;
end;

function TShapeResultSpacing.GetWordSpacing: TTextRunLayoutUnit;
begin
  if FHasSpacing then
    Result := FWordSpacing
  else
    Result := 0;
end;

{ from the style }
function TShapeResultSpacing.SetSpacing(const Description: TFontDescription): Boolean;
begin
  Result := SetSpacing(TextRunUnit(Description.LetterSpacing), TextRunUnit(Description.WordSpacing));
end;

{ text without any spacing takes the short way everywhere }
function TShapeResultSpacing.SetSpacing(LetterSpacing, WordSpacing: TTextRunLayoutUnit): Boolean;
begin
  FHasSpacing := (LetterSpacing <> 0) or (WordSpacing <> 0);
  if not FHasSpacing then
    Exit(False);
  FLetterSpacing := LetterSpacing;
  FWordSpacing := WordSpacing;
  FAllowTabs := True;
  Result := True;
end;

{ for a canvas }
procedure TShapeResultSpacing.SetSpacing(const Description: TFontDescription; NormalizeSpace: Boolean);
begin
  if SetSpacing(Description) then
  begin
    FNormalizeSpace := NormalizeSpace;
    FAllowTabs := False;
  end;
end;

{ first all places where the line can be stretched are counted }
procedure TShapeResultSpacing.BeginExpansionSetup(Expansion: TInlineLayoutUnit; AllowsLeadingExpansion,
  AllowsTrailingExpansion: Boolean);
begin
  Assert(Expansion > 0);
  FAllowsTrailingExpansion := AllowsTrailingExpansion;
  FCountContext := TJustificationContext.Create;
  { otherwise a place at the very beginning would not count }
  FCountContext.IsAfterOpportunity := not AllowsLeadingExpansion;
  FExpansion := Expansion;
  FOpportunities := 0;
  { the second pass must begin like the first }
  FContext := FCountContext;
end;

procedure TShapeResultSpacing.CountOpportunities(Method: TTextJustify; const Text: TStringView16;
  Direction: TTextDirection);
begin
  Inc(FOpportunities, FCountContext.CountOpportunities(Method, Text, Direction));
end;

procedure TShapeResultSpacing.CountOpportunity(Method: TTextJustify; C: WideChar);
begin
  Inc(FOpportunities, FCountContext.CountOpportunity(Method, Ord(C)));
end;

{ now it is known how many places share the room }
procedure TShapeResultSpacing.EndExpansionSetup;
begin
  { the last place is at the end of the line, where room is not wanted }
  if FCountContext.IsAfterOpportunity and not FAllowsTrailingExpansion and (FOpportunities > 0) then
    Dec(FOpportunities);
  if FOpportunities > 0 then
  begin
    FExpansionPerOpportunity := SaturatedInt(FExpansion div FOpportunities);
    FHasSpacing := True;
  end;
end;

function TShapeResultSpacing.HasExpansion: Boolean;
begin
  Result := FOpportunities > 0;
end;

{ The last one gets what the division has left over }
function TShapeResultSpacing.NextExpansion: TTextRunLayoutUnit;
begin
  Assert(FOpportunities > 0);
  FContext.IsAfterOpportunity := True;
  Dec(FOpportunities);
  if FOpportunities = 0 then
  begin
    Result := SaturatedInt(FExpansion);
    FExpansion := 0;
    Exit;
  end;
  Dec(FExpansion, FExpansionPerOpportunity);
  Result := FExpansionPerOpportunity;
end;

{ letters get letter-spacing, spaces both }
function TShapeResultSpacing.ComputeSpacing(Index: LongInt; IsCursive: Boolean): TTextRunLayoutUnit;
var
  C: WideChar;
  IsSpace: Boolean;
begin
  Assert(FHasSpacing);
  C := FText[Index + 1];
  { all characters that count as a space }
  IsSpace := (TreatAsSpace(Ord(C)) or (FNormalizeSpace and IsNormalizedCanvasSpaceCharacter(Ord(C)))) and
    ((C <> #9) or not FAllowTabs);
  { so that the test below sees a normal one }
  if IsSpace and (Ord(C) <> kNoBreakSpaceCharacter) then
    C := #$20;
  Result := 0;
  { the arms by which the letters of a cursive script hold each other would be torn off }
  if (FLetterSpacing <> 0) and (not IsCursive or IsSpace) and not TreatAsZeroWidthSpace(Ord(C)) then
  begin
    Result := FLetterSpacing;
    FIsLetterSpacingApplied := True;
  end;
  if IsSpace and (FAllowWordSpacingAnywhere or (Index <> 0) or (Ord(C) = kNoBreakSpaceCharacter)) then
  begin
    Result := TextRunUnitAdd(Result, FWordSpacing);
    FIsWordSpacingApplied := True;
  end;
end;

{ the room that a justified line puts before and behind the character }
procedure TShapeResultSpacing.ComputeExpansion(Method: TTextJustify; Index: LongInt;
  out Before, After: TTextRunLayoutUnit);
var OpportunityBefore, OpportunityAfter: Boolean;
begin
  Before := 0;
  After := 0;
  if not HasExpansion or (Index >= Length(FText)) then
    Exit;
  FContext.CheckOpportunity(Method, CodePointAt(SV(FText), Index), OpportunityBefore, OpportunityAfter);
  FinalizeComputeExpansion(OpportunityBefore, OpportunityAfter, Before, After);
end;

{ the same for a character that is not in the text, for example a picture }
procedure TShapeResultSpacing.ComputeExpansionOf(Method: TTextJustify; C: WideChar;
  out Before, After: TTextRunLayoutUnit);
var OpportunityBefore, OpportunityAfter: Boolean;
begin
  Before := 0;
  After := 0;
  if not HasExpansion then
    Exit;
  FContext.CheckOpportunity(Method, Ord(C), OpportunityBefore, OpportunityAfter);
  FinalizeComputeExpansion(OpportunityBefore, OpportunityAfter, Before, After);
end;

{ one place can be before the character and one behind it }
procedure TShapeResultSpacing.FinalizeComputeExpansion(OpportunityBefore, OpportunityAfter: Boolean;
  out Before, After: TTextRunLayoutUnit);
begin
  Before := 0;
  After := 0;
  if OpportunityBefore then
  begin
    Before := NextExpansion;
    { that was the last one }
    if not HasExpansion then
      Exit;
  end;
  if OpportunityAfter then
    After := NextExpansion;
end;

end.
