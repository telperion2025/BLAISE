{ harfbuzz.shaper_indic_table - what the characters of Indian scripts, of Khmer
  and of Burmese are in a syllable, and which sequences are syllables. After
  HarfBuzz d639197ed529's src/hb-ot-shaper-indic-table.cc and the machines
  hb-ot-shaper-indic-machine.rl, -khmer-machine.rl and -myanmar-machine.rl, which
  Chromium 150 has. Copyright 2011-2012 Google, Inc. Pascal version copyright (c)
  2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt. }
unit harfbuzz.shaper_indic_table;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses harfbuzz.shaper_syllabic;

{$I harfbuzz.shaper_indic_data.inc}

{ kOt... and kPos... }
procedure HbIndicPropertiesOf(C: LongWord; out Category, Position: Byte);

function HbIndicMachine: THbSyllableMachine;
function HbKhmerMachine: THbSyllableMachine;
function HbMyanmarMachine: THbSyllableMachine;

implementation

procedure HbIndicPropertiesOf(C: LongWord; out Category, Position: Byte);
var Low_, High_, Middle: LongInt;
begin
  Low_ := 0;
  High_ := High(kIndicCategories);
  { the last one that isn't after C }
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_ + 1) div 2;
    if kIndicCategories[Middle] shr 10 <= C then Low_ := Middle else High_ := Middle - 1;
  end;
  { the lowest six bits, and the four above them }
  Category := kIndicCategories[Low_] and $3F;
  Position := kIndicCategories[Low_] shr 6 and $F;
end;

{ the machine that finds the syllables of the scripts of India }
function HbIndicMachine: THbSyllableMachine;
begin
  Result.Columns := @kIndicColumns;
  { where to go from each state }
  Result.Moves := @kIndicMoves;
  { what kind of syllable ends there }
  Result.Ends := @kIndicEnds;
  Result.LastCategory := High(kIndicColumns);
  Result.ColumnCount := Length(kIndicMoves[0]);
  { this kind gets a dotted circle }
  Result.BrokenKind := kIndicBrokenCluster;
end;

{ the one for Khmer }
function HbKhmerMachine: THbSyllableMachine;
begin
  Result.Columns := @kKhmerColumns;
  Result.Moves := @kKhmerMoves;
  Result.Ends := @kKhmerEnds;
  Result.LastCategory := High(kKhmerColumns);
  Result.ColumnCount := Length(kKhmerMoves[0]);
  Result.BrokenKind := kKhmerBrokenCluster;
end;

{ the one for Myanmar }
function HbMyanmarMachine: THbSyllableMachine;
begin
  Result.Columns := @kMyanmarColumns;
  Result.Moves := @kMyanmarMoves;
  Result.Ends := @kMyanmarEnds;
  Result.LastCategory := High(kMyanmarColumns);
  Result.ColumnCount := Length(kMyanmarMoves[0]);
  Result.BrokenKind := kMyanmarBrokenCluster;
end;

end.
