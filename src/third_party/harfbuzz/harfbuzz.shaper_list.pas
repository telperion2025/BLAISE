{ harfbuzz.shaper_list - which shaper a script needs. After HarfBuzz
  d639197ed529's src/hb-ot-shaper.hh, which Chromium 150 has. Copyright 2010-2012
  Google, Inc. Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt. }
unit harfbuzz.shaper_list;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses harfbuzz.unicode, harfbuzz.shaper;

{ GsubScript: the name of the script that was found in the font }
function HbShaperFor(Script: THbScript; Direction: THbDirection; GsubScript: THbTag): THbShaperClass;

implementation

uses harfbuzz.tag, harfbuzz.shaper_arabic, harfbuzz.shaper_hangul, harfbuzz.shaper_hebrew, harfbuzz.shaper_indic,
  harfbuzz.shaper_khmer, harfbuzz.shaper_myanmar, harfbuzz.shaper_thai, harfbuzz.shaper_use;

const
  kLatin = $6C61746E;
  { in the order of Unicode's versions, and within them of their names }
  kUniversal: array[0..87] of string[4] = (
    'Tibt', 'Mong', 'Sinh', 'Buhd', 'Hano', 'Tglg', 'Tagb', 'Limb', 'Tale', 'Bugi', 'Khar', 'Sylo', 'Tfng', 'Bali',
    'Nkoo', 'Phag', 'Cham', 'Kali', 'Lepc', 'Rjng', 'Saur', 'Sund', 'Egyp', 'Java', 'Kthi', 'Mtei', 'Lana', 'Tavt',
    'Batk', 'Brah', 'Mand', 'Cakm', 'Plrd', 'Shrd', 'Takr', 'Dupl', 'Gran', 'Khoj', 'Sind', 'Mahj', 'Mani', 'Modi',
    'Hmng', 'Phlp', 'Sidd', 'Tirh', 'Ahom', 'Mult', 'Adlm', 'Bhks', 'Marc', 'Newa', 'Gonm', 'Soyo', 'Zanb', 'Dogr',
    'Gong', 'Rohg', 'Maka', 'Medf', 'Sogo', 'Sogd', 'Elym', 'Nand', 'Hmnp', 'Wcho', 'Chrs', 'Diak', 'Kits', 'Yezi',
    'Cpmn', 'Ougr', 'Tnsa', 'Toto', 'Vith', 'Kawi', 'Nagm', 'Gara', 'Gukh', 'Krai', 'Onao', 'Sunu', 'Todr', 'Tutg',
    'Berf', 'Sidt', 'Tayo', 'Tols');

function HbShaperFor(Script: THbScript; Direction: THbDirection; GsubScript: THbTag): THbShaperClass;
var IsDefault: Boolean; I: LongInt;
begin
  { the font has nothing for this script }
  IsDefault := (GsubScript = kHbDefaultScriptTag) or (GsubScript = kLatin);
  Result := THbShaper;
  case Script of
    $41726162, $53797263: { Arab, Syrc }
      if ((GsubScript <> kHbDefaultScriptTag) or (Script = $41726162)) and HbIsHorizontal(Direction) then
        Result := THbArabicShaper;
    $54686169, $4C616F6F: Result := THbThaiShaper; { Thai, Laoo }
    $48616E67: Result := THbHangulShaper; { Hang }
    $48656272: Result := THbHebrewShaper; { Hebr }
    { Beng, Deva, Gujr, Guru, Knda, Mlym, Orya, Taml, Telu }
    $42656E67, $44657661, $47756A72, $47757275, $4B6E6461, $4D6C796D, $4F727961, $54616D6C, $54656C75:
      if IsDefault then
      else if GsubScript and $FF = Ord('3') then Result := THbUniversalShaper
      else Result := THbIndicShaper;
    $4B686D72: Result := THbKhmerShaper; { Khmr }
    { a font with mymr has no rules for reordering }
    $4D796D72: if not IsDefault and (GsubScript <> $6D796D72) then Result := THbMyanmarShaper; { Mymr }
    $51616167: Result := THbZawgyiShaper; { Qaag }
  else
    { for all others the font must have something, or there is nothing to do }
    if not IsDefault then
      for I := 0 to High(kUniversal) do
        if HbTag(kUniversal[I]) = Script then Exit(THbUniversalShaper);
  end;
end;

end.
