{ harfbuzz.base - where the lines are on which letters of several scripts stand
  together, from the table BASE of a font. After hb-ot-layout-base-table.hh of
  the HarfBuzz that is in Chromium 150. Copyright 2016 Elie Roux, 2018 Google,
  Inc., 2018-2019 Ebrahim Byagowi. Pascal version copyright (c) 2026
  Andrew Christison. HarfBuzz's old MIT licence, see licences/harfbuzz.txt.

  What is different here:
  - Only hb_ot_layout_get_baseline is there, and it does not move the lines
    along with the variations of a font. }
unit harfbuzz.base;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses harfbuzz.unicode, harfbuzz.layout;

{ False: the font does not say. Position is in the scale of Font }
function HbOtLayoutGetBaseline(Font: THbFont; Baseline: THbTag; IsVertical: Boolean; Script: THbTag;
  out Position: LongInt): Boolean;

implementation

uses skrifa.font_data;

function FindScript(const Scripts: TFontData; Script: THbTag): TFontData;
var Low_, High_, Middle: LongInt; Tag: LongWord;
begin
  { they are in order, so it is halved again and again }
  Low_ := 0;
  High_ := LongInt(Scripts.U16(0)) - 1;
  while Low_ <= High_ do
  begin
    Middle := (Low_ + High_) div 2;
    Tag := Scripts.U32(2 + 6 * Middle);
    if Tag = Script then Exit(Scripts.At16(2 + 6 * Middle + 4));
    if Tag < Script then Low_ := Middle + 1 else High_ := Middle - 1;
  end;
  { nothing }
  Result := Scripts.From(Scripts.Size);
end;

function HbOtLayoutGetBaseline(Font: THbFont; Baseline: THbTag; IsVertical: Boolean; Script: THbTag;
  out Position: LongInt): Boolean;
var
  Base, Axis, Tags, Scripts, Chosen, Values, Coordinate: TFontData; Index: LongInt; Tag: LongWord;
begin
  Position := 0;
  Result := False;
  Base := Font.Face.Font.Table('BASE');
  { the font has no such table, or one that isn't known }
  if Base.U16(0) <> 1 then Exit;
  if IsVertical then Axis := Base.At16(6) else Axis := Base.At16(4);
  Tags := Axis.At16(0);
  Scripts := Axis.At16(2);
  Chosen := FindScript(Scripts, Script);
  { what the font says for all scripts that it doesn't name }
  if Chosen.IsEmpty then Chosen := FindScript(Scripts, HbTag('DFLT'));
  Values := Chosen.At16(0);
  if Values.IsEmpty then Exit;
  Index := 0;
  { which place the line has in the list }
  while True do
  begin
    if Index >= Tags.U16(0) then Exit;
    Tag := Tags.U32(2 + 4 * Index);
    if Tag = Baseline then Break;
    Inc(Index);
  end;
  if Index >= Values.U16(2) then Exit;
  Coordinate := Values.At16(4 + 2 * Index);
  { a kind that isn't known }
  if not (Coordinate.U16(0) in [1..3]) then Exit;
  if IsVertical then Position := Font.EmScaleX(Coordinate.I16(2))
  else Position := Font.EmScaleY(Coordinate.I16(2));
  Result := True;
end;

end.
