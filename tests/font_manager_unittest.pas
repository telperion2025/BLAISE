{ font_manager_unittest - tests of skia.font_manager. Written for BLAISE:
  Skia's own tests need fontconfig. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit font_manager_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, skia.typeface, skia.font_manager, skrifa_cff_unittest, test_font, blaise.testing;

{ a font with several weights in one file }
const kFamily = 'Blaise CFF2 Test';

{ how often a file was read }
var ReadCount: LongInt;

{ files that are made here instead of being read }
function ReadFont(const Name: RawByteString): TBytes;
begin
  Inc(ReadCount);
  if Name = 'cff2' then Exit(VariedCffFontBytes);
  if Name = 'boxes' then Exit(VariableFontBytes);
  Result := nil;
end;

{ only the weight differs }
function StyleOf(Weight: LongInt): TSkFontStyle;
begin
  Result := Default(TSkFontStyle);
  Result.Weight := Weight;
  Result.Width := 5;
end;

{ a font file can hold weights that have names of their own }
procedure NamedInstances;
const
  { asked for, and what is there }
  kWeights: array[0..6, 0..1] of LongInt = ((100, 200), (200, 200), (400, 400), (500, 400), (650, 700), (700, 700),
    (900, 700));
var Manager: TSkFontManager; Face: TSkTypeface; I: LongInt;
begin
  Manager := TSkFontManager.Create(ReadFont);
  EXPECT_TRUE(Manager.AddFile('boxes'));
  EXPECT_TRUE(Manager.AddFile('cff2'));
  EXPECT_FALSE(Manager.AddFile('none'));
  { one name for all of them }
  EXPECT_EQ(2, Length(Manager.FamilyNames));
  for I := 0 to High(kWeights) do
  begin
    Face := Manager.MatchFamilyStyle(kFamily, StyleOf(kWeights[I, 0]));
    EXPECT_TRUE(Face <> nil);
    EXPECT_EQ(kWeights[I, 1], Face.FontStyle.Weight);
  end;
  { the same one each time }
  EXPECT_TRUE(Face = Manager.MatchFamilyStyle(kFamily, StyleOf(700)));
  { no such family }
  EXPECT_TRUE(Manager.MatchFamilyStyle('Another', StyleOf(400)) = nil);
  Manager.Free;
end;

{ two weights of one file need the file only once }
procedure InstancesShareTheFile;
var Manager: TSkFontManager; Light, Bold: TSkTypeface;
begin
  Manager := TSkFontManager.Create(ReadFont);
  Manager.AddFile('cff2');
  ReadCount := 0;
  Light := Manager.MatchFamilyStyle(kFamily, StyleOf(200));
  Bold := Manager.MatchFamilyStyle(kFamily, StyleOf(700));
  EXPECT_TRUE(Light <> Bold);
  EXPECT_TRUE(Pointer(Light.Font.Bytes) = Pointer(Bold.Font.Bytes));
  EXPECT_EQ(1, ReadCount);
  Manager.Free;
end;

{ the most that was read at once, and how much in all }
var PartBytes: LongInt;

function ReadPartOfFont(const Name: RawByteString; Offset: Int64; Count: LongInt): TBytes;
begin
  Result := Copy(ReadFont(Name), Offset, Count);
  Dec(ReadCount);
  Inc(PartBytes, Length(Result));
end;

{ with parts of files nothing else changes, but a file is only read when a font of it is used }
procedure PartsAreEnoughToFindAFont;
var Whole, Parts: TSkFontManager; A, B: TSkTypeface; I: LongInt;
begin
  Whole := TSkFontManager.Create(ReadFont);
  Parts := TSkFontManager.Create(ReadFont, ReadPartOfFont);
  EXPECT_TRUE(Whole.AddFile('boxes'));
  EXPECT_TRUE(Whole.AddFile('cff2'));
  ReadCount := 0;
  PartBytes := 0;
  EXPECT_TRUE(Parts.AddFile('boxes'));
  EXPECT_TRUE(Parts.AddFile('cff2'));
  EXPECT_FALSE(Parts.AddFile('none'));
  EXPECT_EQ(Length(Whole.FamilyNames), Length(Parts.FamilyNames));
  EXPECT_TRUE(PartBytes < Length(VariedCffFontBytes) + Length(VariableFontBytes));
  { a character that no font has: all were asked, and none was read }
  EXPECT_TRUE(Parts.MatchCharacter($4E00, 'en') = nil);
  EXPECT_EQ(0, ReadCount);
  for I := 1 to 9 do
  begin
    A := Whole.MatchFamilyStyle(kFamily, StyleOf(I * 100));
    B := Parts.MatchFamilyStyle(kFamily, StyleOf(I * 100));
    EXPECT_EQ(A.FontStyle.Weight, B.FontStyle.Weight);
    { this one has its letters }
    EXPECT_EQ(Length(A.Font.Bytes), Length(B.Font.Bytes));
  end;
  Whole.Free;
  Parts.Free;
end;

procedure RegisterTests;
begin
  TEST('FontManagerTest', 'PartsAreEnoughToFindAFont', PartsAreEnoughToFindAFont);
  TEST('FontManagerTest', 'NamedInstances', NamedInstances);
  TEST('FontManagerTest', 'InstancesShareTheFile', InstancesShareTheFile);
end;

end.
