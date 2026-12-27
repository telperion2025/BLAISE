{ font_manager_unittest - tests of skia.font_manager. Written for BLAISE:
  Skia's own tests need fontconfig. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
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

procedure RegisterTests;
begin
  TEST('FontManagerTest', 'NamedInstances', NamedInstances);
  TEST('FontManagerTest', 'InstancesShareTheFile', InstancesShareTheFile);
end;

end.
