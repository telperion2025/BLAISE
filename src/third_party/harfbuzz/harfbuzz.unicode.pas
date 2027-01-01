{ harfbuzz.unicode - what HarfBuzz has to know about characters. After HarfBuzz
  d639197ed529's src/hb-unicode.hh, hb-unicode.cc, hb-common.cc and hb-icu.cc,
  which Chromium 150 has. Copyright 2009-2015 Red Hat, Inc., Google, Inc. and
  others. Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/harfbuzz.txt.

  What is different here:
  - A script is the four letters of ISO 15924 as in HarfBuzz; a language is a
    text in small letters. }
unit harfbuzz.unicode;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

uses icu.uchar;

type
  THbTag = LongWord;
  THbScript = THbTag;
  THbDirection = (kHbInvalidDirection, kHbLtr, kHbRtl, kHbTtb, kHbBtt);

  { how wide a space is; those up to 16 are that part of an em }
  THbSpace = (kNotSpace, kSpaceEm, kSpaceEm2, kSpaceEm3, kSpaceEm4, kSpaceEm5, kSpaceEm6, kSpaceEm16 = 16,
    kSpace4Em18, kSpace, kSpaceFigure, kSpacePunctuation, kSpaceNarrow);

const
  kHbInvalidScript = 0;
  kHbCommonScript = $5A797979;
  kHbInheritedScript = $5A696E68;
  kHbUnknownScript = $5A7A7A7A;

{ of four characters }
function HbTag(const Name: AnsiString): THbTag;
function HbTagName(Tag: THbTag): AnsiString;
{ of the four letters }
function HbScriptOfName(const Name: RawByteString): THbScript;
{ a language, as a page names it, the way it is compared here }
function HbLanguage(const Name: RawByteString): RawByteString;
{ of an ICU script }
function HbScriptOf(IcuScript: LongInt): THbScript;
{ kHbInvalidDirection: it is written both ways }
function HbHorizontalDirection(Script: THbScript): THbDirection;
function HbIsHorizontal(Direction: THbDirection): Boolean; inline;
function HbIsVertical(Direction: THbDirection): Boolean; inline;
function HbIsForward(Direction: THbDirection): Boolean; inline;
function HbIsBackward(Direction: THbDirection): Boolean; inline;
function HbReverse(Direction: THbDirection): THbDirection; inline;

{ Unicode's combining class, but moved for scripts where fonts expect marks in
  another order }
function ModifiedCombiningClass(C: LongWord): Byte;
function IsVariationSelector(C: LongWord): Boolean; inline;
{ not to be seen if the font has no glyph for it }
function IsDefaultIgnorable(C: LongWord): Boolean;
function SpaceFallbackType(C: LongWord): THbSpace;
{ its form for vertical text, or C itself }
function VerticalCharFor(C: LongWord): LongWord;
function IsMarkCategory(Category: TCharCategory): Boolean; inline;
{ in NFC }
function HbCompose(A, B: LongWord; out AB: LongWord): Boolean;
{ one step; B may become 0 }
function HbDecompose(AB: LongWord; out A, B: LongWord): Boolean;

implementation

uses icu.normalizer2, icu.uscript;

const
  { from classes 10 to 36 }
  kModifiedFrom10: array[10..36] of Byte = (
    { Hebrew: the order of the SBL Hebrew manual }
    22, 15, 16, 17, 23, 18, 19, 20, 21, 14, 24, 12, 25, 13, 10, 11, 26,
    { Arabic: shadda goes before the others }
    28, 29, 30, 31, 32, 33, 27, 34, 35,
    { Syriac }
    36);

function HbTag(const Name: AnsiString): THbTag;
var I: LongInt; C: Byte;
begin
  Result := 0;
  for I := 1 to 4 do
  begin
    { spaces if it is too short }
    if I <= Length(Name) then C := Ord(Name[I]) else C := 32;
    Result := Result shl 8 or C;
  end;
end;

function HbTagName(Tag: THbTag): AnsiString;
begin
  Result := Chr(Tag shr 24) + Chr(Tag shr 16 and 255) + Chr(Tag shr 8 and 255) + Chr(Tag and 255);
end;

function HbScriptOfName(const Name: RawByteString): THbScript;
begin
  if Name = '' then Exit(kHbInvalidScript);
  { one capital and three small letters }
  Result := HbTag(Name) and $DFDFDFDF or $00202020;
  { old names, and those of a way to write another script }
  case Result of
    $51616169: Result := kHbInheritedScript; { Qaai }
    $51616163: Result := $436F7074; { Qaac: Copt }
    $4172616E: Result := $41726162; { Aran: Arab }
    $43797273: Result := $4379726C; { Cyrs: Cyrl }
    $47656F6B: Result := $47656F72; { Geok: Geor }
    $48616E73, $48616E74: Result := $48616E69; { Hans, Hant: Hani }
    $4A616D6F: Result := $48616E67; { Jamo: Hang }
    $4C617466, $4C617467: Result := $4C61746E; { Latf, Latg: Latn }
    $53797265, $5379726A, $5379726E: Result := $53797263; { Syre, Syrj, Syrn: Syrc }
  else
    { not four letters }
    if Result and $E0E0E0E0 <> $40606060 then Result := kHbUnknownScript;
  end;
end;

function HbLanguage(const Name: RawByteString): RawByteString;
var I: SizeInt;
begin
  Result := Name;
  for I := 1 to Length(Result) do
    { up to the first character that no language has }
    case Result[I] of
      'a'..'z', '0'..'9', '-': ;
      'A'..'Z': Result[I] := Chr(Ord(Result[I]) + 32);
      '_': Result[I] := '-';
    else
      SetLength(Result, I - 1);
      Break;
    end;
end;

function HbScriptOf(IcuScript: LongInt): THbScript;
begin
  { no script at all }
  if IcuScript = USCRIPT_INVALID_CODE then Exit(kHbInvalidScript);
  Result := HbScriptOfName(uscript_getShortName(IcuScript));
end;

function HbHorizontalDirection(Script: THbScript): THbDirection;
begin
  case Script of
    $41726162, { Arab }
    $48656272, { Hebr }
    $53797263, { Syrc }
    $54686161, { Thaa }
    $43707274, { Cprt }
    $4B686172, { Khar }
    $50686E78, { Phnx }
    $4E6B6F6F, { Nkoo }
    $4C796469, { Lydi }
    $41767374, { Avst }
    $41726D69, { Armi }
    $50686C69, { Phli }
    $50727469, { Prti }
    $53617262, { Sarb }
    $4F726B68, { Orkh }
    $53616D72, { Samr }
    $4D616E64, { Mand }
    $4D657263, { Merc }
    $4D65726F, { Mero }
    $4D616E69, { Mani }
    $4D656E64, { Mend }
    $4E626174, { Nbat }
    $4E617262, { Narb }
    $50616C6D, { Palm }
    $50686C70, { Phlp }
    $48617472, { Hatr }
    $41646C6D, { Adlm }
    $526F6867, { Rohg }
    $536F676F, { Sogo }
    $536F6764, { Sogd }
    $456C796D, { Elym }
    $43687273, { Chrs }
    $59657A69, { Yezi }
    $4F756772, { Ougr }
    $47617261, { Gara }
    $53696474: { Sidt }
      Result := kHbRtl;
    $48756E67, { Hung }
    $4974616C, { Ital }
    $52756E72, { Runr }
    $54666E67: { Tfng }
      Result := kHbInvalidDirection;
  else
    Result := kHbLtr;
  end;
end;

{ across the page }
function HbIsHorizontal(Direction: THbDirection): Boolean;
begin
  Result := (Direction = kHbLtr) or (Direction = kHbRtl);
end;

{ down or up }
function HbIsVertical(Direction: THbDirection): Boolean;
begin
  Result := (Direction = kHbTtb) or (Direction = kHbBtt);
end;

{ the way in which the memory goes }
function HbIsForward(Direction: THbDirection): Boolean;
begin
  Result := (Direction = kHbLtr) or (Direction = kHbTtb);
end;

{ the other way }
function HbIsBackward(Direction: THbDirection): Boolean;
begin
  Result := (Direction = kHbRtl) or (Direction = kHbBtt);
end;

{ by its number }
function HbReverse(Direction: THbDirection): THbDirection;
const Other: array[THbDirection] of THbDirection = (kHbInvalidDirection, kHbRtl, kHbLtr, kHbBtt, kHbTtb);
begin
  Result := Other[Direction];
end;

function ModifiedCombiningClass(C: LongWord): Byte;
begin
  case C of
    { the Tai Tham sakot and the Tibetan padma after all vowels and tones }
    $1A60, $0FC6: Exit(254);
    { the Tibetan tsa-phru before U+0F74 }
    $0F39: Exit(127);
  end;
  Result := GetCombiningClass(C);
  case Result of
    10..36: Result := kModifiedFrom10[Result];
    { length marks of Telugu, before the virama }
    84: Result := 4;
    91: Result := 5;
    { Thai's u and uu, before U+0E3A }
    103: Result := 3;
    { Tibetan: u before i }
    130: Result := 132;
    132: Result := 131;
  end;
end;

function IsVariationSelector(C: LongWord): Boolean;
begin
  Result := ((C >= $FE00) and (C <= $FE0F)) or ((C >= $E0100) and (C <= $E01EF));
end;

{ Not the same as Unicode's property: the fillers of Hangul are wide, and
  U+1BCA0 to U+1BCA3 are to be seen }
function IsDefaultIgnorable(C: LongWord): Boolean;
begin
  case C of
    $00AD, $034F, $061C, $17B4..$17B5, $180B..$180E, $200B..$200F, $202A..$202E, $2060..$206F, $FE00..$FE0F, $FEFF,
    $FFF0..$FFF8, $1D173..$1D17A, $E0000..$E0FFF: Result := True;
  else
    Result := False;
  end;
end;

{ spaces by their width: parts of an em }
function SpaceFallbackType(C: LongWord): THbSpace;
begin
  case C of
    $0020, $00A0: Result := kSpace;
    $2000, $2002: Result := kSpaceEm2;
    $2001, $2003, $3000: Result := kSpaceEm;
    $2004: Result := kSpaceEm3;
    $2005: Result := kSpaceEm4;
    $2006: Result := kSpaceEm6;
    { as wide as a digit }
    $2007: Result := kSpaceFigure;
    { as wide as a point }
    $2008: Result := kSpacePunctuation;
    $2009: Result := kSpaceEm5;
    $200A: Result := kSpaceEm16;
    $202F: Result := kSpaceNarrow;
    $205F: Result := kSpace4Em18;
  else
    Result := kNotSpace;
  end;
end;

{ the form of a sign for vertical text }
function VerticalCharFor(C: LongWord): LongWord;
begin
  case C of
    $2013: Result := $FE32;
    $2014: Result := $FE31;
    $2025: Result := $FE30;
    $2026: Result := $FE19;
    $3001: Result := $FE11;
    $3002: Result := $FE12;
    $3008: Result := $FE3F;
    $3009: Result := $FE40;
    $300A: Result := $FE3D;
    $300B: Result := $FE3E;
    $300C: Result := $FE41;
    $300D: Result := $FE42;
    $300E: Result := $FE43;
    $300F: Result := $FE44;
    $3010: Result := $FE3B;
    $3011: Result := $FE3C;
    $3014: Result := $FE39;
    $3015: Result := $FE3A;
    $3016: Result := $FE17;
    $3017: Result := $FE18;
    $FE4F: Result := $FE34;
    $FF01: Result := $FE15;
    $FF08: Result := $FE35;
    $FF09: Result := $FE36;
    $FF0C: Result := $FE10;
    $FF1A: Result := $FE13;
    $FF1B: Result := $FE14;
    $FF1F: Result := $FE16;
    $FF3B: Result := $FE47;
    $FF3D: Result := $FE48;
    $FF3F: Result := $FE33;
    $FF5B: Result := $FE37;
    $FF5D: Result := $FE38;
  else
    { all others are the same }
    Result := C;
  end;
end;

{ all three kinds of marks }
function IsMarkCategory(Category: TCharCategory): Boolean;
begin
  Result := Category in [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark, TCharCategory.CombiningSpacingMark];
end;

{ a letter and a mark as one character }
function HbCompose(A, B: LongWord; out AB: LongWord): Boolean;
var R: LongInt;
begin
  AB := 0;
  { nothing goes together with 0 }
  if (A = 0) or (B = 0) then Exit(False);
  R := ComposePair(A, B);
  { less than 0: there is none }
  Result := R >= 0;
  if Result then AB := R;
end;

{ one character as a letter and a mark }
function HbDecompose(AB: LongWord; out A, B: LongWord): Boolean;
var X, Y: LongInt;
begin
  { one step only: the letter may have parts again }
  Result := GetRawDecomposition(AB, X, Y);
  if Result then
  begin
    A := X;
    B := Y;
  end
  { it has no parts }
  else begin
    A := AB;
    B := 0;
  end;
end;

end.
