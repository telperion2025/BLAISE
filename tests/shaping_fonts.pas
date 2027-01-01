{ shaping_fonts - the fonts for tests of blink.font and what is built on it.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit shaping_fonts;

{$mode delphi}{$H+}

interface

uses SysUtils, blink.font, blink.font_description;

{ from now on FontCache has only these fonts: Arimo, DejaVu Sans, Lohit Devanagari, M+ 1p and Ahem }
procedure UseTestFonts;
{ the file: one of those, ArimoBold, or that as BoldWoff and BoldWoff2. nil if there is none }
function ReadTestFont(const Name: RawByteString): TBytes;
{ of that family, and else of what has the character }
function TestDescription(const Family: UnicodeString; Size: Single): TFontDescription;
function CreateTestFont(const Family: UnicodeString; Size: Single): TFont;

implementation

uses base.base64, base.strings.string_view, compression_utils, blink.atomic_string, blink.font_cache,
  skia.font_manager;

{ the files are packed and written as text }
const
{$I shaping_fonts.inc}

  kNames: array[0..5] of string = ('Arimo', 'ArimoBold', 'DejaVu', 'LohitDevanagari', 'Mplus', 'Ahem');

type
  TRow = string[112];

var
  Manager: TSkFontManager;

{ joins the lines, and unpacks them }
function Unpack(const Rows: array of TRow): TBytes;
var Text, Packed_, Bytes: RawByteString; Row: TRow;
begin
  Text := '';
  for Row in Rows do Text := Text + Row;
  Bytes := '';
  Result := nil;
  if not Base64Decode(SV(Text), Packed_) or not GzipUncompress(Packed_, Bytes) then Exit;
  SetLength(Result, Length(Bytes));
  Move(Bytes[1], Result[0], Length(Bytes));
end;

{ the font manager asks for them by name }
function ReadTestFont(const Name: RawByteString): TBytes;
begin
  if Name = 'Arimo' then Result := Unpack(kArimo)
  else if Name = 'ArimoBold' then Result := Unpack(kArimoBold)
  else if Name = 'DejaVu' then Result := Unpack(kDejaVu)
  else if Name = 'LohitDevanagari' then Result := Unpack(kLohitDevanagari)
  else if Name = 'Mplus' then Result := Unpack(kMplus)
  else if Name = 'Ahem' then Result := Unpack(kAhem)
  else if Name = 'BoldWoff' then Result := Unpack(kBoldWoff)
  else if Name = 'BoldWoff2' then Result := Unpack(kBoldWoff2)
  else Result := nil;
end;

{ the pages of the tests use only these, so that the results are the same
  everywhere }
procedure UseTestFonts;
var Name: string;
begin
  if Manager = nil then
  begin
    Manager := TSkFontManager.Create(ReadTestFont);
    for Name in kNames do Manager.AddFile(Name);
    Manager.DefaultFamily := 'Arimo';
    { the font that pages have when they ask for none }
    Manager.AddAlias('Times New Roman', 'Arimo');
  end;
  FontCache.FontManager := Manager;
end;

{ a style that asks for this font only }
function TestDescription(const Family: UnicodeString; Size: Single): TFontDescription;
begin
  Result := TFontDescription.Create;
  Result.Family := [TFontFamily.Create(TAtomicString.Create(Family), False)];
  Result.SpecifiedSize := Size;
  Result.ComputedSize := Size;
  Result.AdjustedSize := Size;
end;

function CreateTestFont(const Family: UnicodeString; Size: Single): TFont;
begin
  Result := TFont.Create(TestDescription(Family, Size), TFontSelector.Create);
end;

{ at the end of the program }
finalization
  Manager.Free;
end.
