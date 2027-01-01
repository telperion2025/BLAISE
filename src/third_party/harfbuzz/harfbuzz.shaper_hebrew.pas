{ harfbuzz.shaper_hebrew - Hebrew: letters with points for fonts that don't
  place the points. After HarfBuzz d639197ed529's src/hb-ot-shaper-hebrew.cc,
  which Chromium 150 has. Copyright 2010-2012 Google, Inc. Pascal version
  copyright (c) 2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt. }
unit harfbuzz.shaper_hebrew;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses harfbuzz.unicode, harfbuzz.buffer, harfbuzz.shaper;

type
  { only two things are special: old fonts, and the order of some marks }
  THbHebrewShaper = class(THbShaper)
  public
    { letters with points in one glyph }
    function Compose(A, B: LongWord; out AB: LongWord): Boolean; override;
    procedure ReorderMarks(Buffer: THarfBuzzBuffer; Start, End_: LongInt); override;
    class function GposTag: THbTag; override;
  end;

{ the rest is as in all scripts }
implementation

uses harfbuzz.fallback;

const
  { those of ModifiedCombiningClass }
  kSheva = 22;
  kHiriq = 23;
  kPatah = 20;
  kQamats = 21;
  kMeteg = 25;
  { a letter, a point and what they are together. Unicode never puts them together by itself }
  kPointed: array[0..13, 0..2] of Word = (
    ($05D9, $05B4, $FB1D), ($05F2, $05B7, $FB1F), ($05D0, $05B7, $FB2E), ($05D0, $05B8, $FB2F), ($05D5, $05B9, $FB4B),
    ($FB2A, $05BC, $FB2C), ($FB2B, $05BC, $FB2D), ($05D1, $05BF, $FB4C), ($05DB, $05BF, $FB4D), ($05E4, $05BF, $FB4E),
    ($05E9, $05C1, $FB2A), ($FB49, $05C1, $FB2C), ($05E9, $05C2, $FB2B), ($FB49, $05C2, $FB2D));
  { with a dagesh }
  kDagesh = $05BC;
  kDageshForms: array[$05D0..$05EA] of Word = ($FB30, $FB31, $FB32, $FB33, $FB34, $FB35, $FB36, 0, $FB38, $FB39, $FB3A,
    $FB3B, $FB3C, 0, $FB3E, 0, $FB40, $FB41, 0, $FB43, $FB44, 0, $FB46, $FB47, $FB48, $FB49, $FB4A);

function THbHebrewShaper.Compose(A, B: LongWord; out AB: LongWord): Boolean;
var I: LongInt;
begin
  Result := HbCompose(A, B, AB);
  { a font that places the points needs no letters with points }
  if Result or Plan.HasGposMark then Exit;
  if (B = kDagesh) and (A >= Low(kDageshForms)) and (A <= High(kDageshForms)) then
  begin
    AB := kDageshForms[A];
    { 0: there is none with this letter }
    Exit(AB <> 0);
  end;
  for I := 0 to High(kPointed) do
    if (kPointed[I, 0] = A) and (kPointed[I, 1] = B) then
    begin
      AB := kPointed[I, 2];
      Exit(True);
    end;
end;

{ patah or qamats, then sheva or hiriq, then meteg: the meteg goes between them }
procedure THbHebrewShaper.ReorderMarks(Buffer: THarfBuzzBuffer; Start, End_: LongInt);
var I: LongInt; T: THbGlyphInfo;
begin
  for I := Start + 2 to End_ - 1 do
    if (Buffer.Info[I - 2].CombiningClass in [kPatah, kQamats]) and
      (Buffer.Info[I - 1].CombiningClass in [kSheva, kHiriq]) and
      (Buffer.Info[I].CombiningClass in [kMeteg, kHbBelow]) then
    begin
      { their clusters become one, as they change places }
      Buffer.MergeClusters(I - 1, I + 1);
      { the two marks change places }
      T := Buffer.Info[I - 1];
      Buffer.Info[I - 1] := Buffer.Info[I];
      Buffer.Info[I] := T;
      Exit;
    end;
end;

{ fonts that have no rules for it are not used for marks }
class function THbHebrewShaper.GposTag: THbTag;
begin
  Result := HbTag('hebr');
end;

end.
