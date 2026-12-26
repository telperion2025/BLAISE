{ test_font - the font that the tests of skrifa.* and harfbuzz.* use, and what
  HarfBuzz makes of texts in it. Copyright (c) 2026 telperion2025. BSD licence,
  see LICENSE. }
unit test_font;

{$mode delphi}{$H+}

interface

uses SysUtils, skrifa.font;

type
  { the characters in hexadecimal; for each glyph its number, cluster, offsets and advances }
  TShapingCase = record
    Text, Direction, Language: string;
    Size: LongInt;
    Features, Glyphs: string;
  end;

const
{$I font_data.inc}

function CreateTestFont: TSkrifaFont;

implementation

function CreateTestFont: TSkrifaFont;
var Bytes: TBytes;
begin
  SetLength(Bytes, Length(kTestFont));
  Move(kTestFont[0], Bytes[0], Length(kTestFont));
  Result := TSkrifaFont.Create(Bytes);
end;

end.
