{ skia.font_manager - which font files there are, and which of them is the one
  for a name or a character. After include/core/SkFontMgr.h,
  src/ports/SkFontConfigInterface_direct.cpp of the Skia that is in Chromium
  150, and Chromium's ui/gfx/font_fallback_linux.cc. Copyright 2009-2015 Google
  Inc., Copyright 2014 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt and LICENSE.

  What is different here:
  - Those ask the library fontconfig, which reads its settings and all fonts of
    the system. This has a list of files instead, and a list of names that mean
    another one. It chooses among them as fontconfig does.
  - Whether a font is made for a language is judged by one of its letters, and
    for Chinese, Japanese and Korean also by what the font says itself. }
unit skia.font_manager;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses SysUtils, Classes, base.memory.scoped_refptr, skrifa.variations, skia.typeface;

type
  { an empty result: there is no such file }
  TSkReadFile = function(const Name: RawByteString): TBytes;
  { Count bytes from Offset on, or fewer at the end of the file }
  TSkReadPart = function(const Name: RawByteString; Offset: Int64; Count: LongInt): TBytes;

  TSkFontManager = class
  private type
    TEntry = class
      FileName: RawByteString;
      Index: LongInt;
      { of a variable font, for one of those that it has a name for }
      Settings: TVariationSettings;
      { the first one of the same file, or nil if this is it }
      First: TEntry;
      Names, UniqueNames: TArray<UnicodeString>;
      Style: TSkFontStyle;
      { once somebody has asked for it }
      Typeface: scoped_refptr<TSkTypeface>;
      { with its names and which characters it has, but without letters. Not set if the whole file was read }
      Outline: scoped_refptr<TSkTypeface>;
    end;
    TAlias = record
      Key, Family: UnicodeString;
    end;
  private
    FReadFile: TSkReadFile;
    FReadPart: TSkReadPart;
    FLastResorts: TArray<UnicodeString>;
    FEntries: array of TEntry;
    { the same, from the one that is asked first for a character }
    FSorted: array of TEntry;
    FAliases: array of TAlias;
    FDefaultFamily: UnicodeString;
    FIsSorted: Boolean;
    { what is used when nothing else fits }
    procedure SetDefaultFamily(const Value: UnicodeString);
    { done when the first question comes }
    procedure Sort;
    function IsLastResort(Entry: TEntry): Boolean;
    { files are read as late as possible }
    function Load(Entry: TEntry): TSkTypeface;
    { good enough for questions about names and characters }
    function OutlineOf(Entry: TEntry): TSkTypeface;
    { the tables of a font in a file that such questions need, as a font of their own. Count: how many are in the file }
    function Excerpt(const FileName: RawByteString; Index: LongInt; out Count: LongInt): TBytes;
    function IsForLanguage(Entry: TEntry; const Language: RawByteString): Boolean;
    function FamilyIs(Entry: TEntry; const Family: UnicodeString): Boolean;
    { the entry that is nearest }
    function Match(const Family: UnicodeString; const Style: TSkFontStyle): TEntry;
    function GetFamilyNames: TArray<UnicodeString>;
  public
    { With ReadPart only a little of each file is read before the font is used }
    constructor Create(ReadFile: TSkReadFile; ReadPart: TSkReadPart = nil);
    destructor Destroy; override;
    { all fonts that are in it. False if there are none. Of two that are as good, the one added first is taken }
    function AddFile(const FileName: RawByteString): Boolean;
    { who asks for Name gets Family }
    procedure AddAlias(const Name, Family: UnicodeString);
    { what Name leads to }
    function Resolve(const Name: UnicodeString): UnicodeString;
    { nil if there is no such family. The typeface belongs to the font manager }
    function MatchFamilyStyle(const Family: UnicodeString; const Style: TSkFontStyle): TSkTypeface;
    { by the full name of one font, or its name for PostScript }
    function MatchUniqueName(const Name: UnicodeString): TSkTypeface;
    { some font, if there is any }
    function MatchAny(const Style: TSkFontStyle): TSkTypeface;
    { some font that has C, best one for Language, such as zh-TW. nil if no font has it }
    function MatchCharacter(C: LongWord; const Language: RawByteString): TSkTypeface;
    { asked first for characters, and used for "sans", "serif" and "monospace" if those have no alias }
    property DefaultFamily: UnicodeString read FDefaultFamily write SetDefaultFamily;
    { Families with a part of these in their name (small letters) are only asked for a character when no other has it:
      fonts made of dots, and those with coloured pictures. Set this before the first question }
    property LastResorts: TArray<UnicodeString> read FLastResorts write FLastResorts;
    property FamilyNames: TArray<UnicodeString> read GetFamilyNames;
  end;

implementation

uses skrifa.font;

{ fontconfig's scales, on which it compares }
function FcWeight(Weight: LongInt): LongInt;
const
  kFrom: array[0..11] of LongInt = (100, 200, 300, 350, 380, 400, 500, 600, 700, 800, 900, 1000);
  kTo: array[0..11] of LongInt = (0, 40, 50, 55, 75, 80, 100, 180, 200, 205, 210, 215);
var I: LongInt;
begin
  if Weight < kFrom[0] then Exit(kTo[0]);
  for I := 0 to High(kFrom) - 1 do
    if Weight < kFrom[I + 1] then
      Exit(kTo[I] + (Weight - kFrom[I]) * (kTo[I + 1] - kTo[I]) div (kFrom[I + 1] - kFrom[I]));
  Result := kTo[High(kTo)];
end;

{ percent of the normal width }
function FcWidth(Width: LongInt): LongInt;
const kWidths: array[1..9] of LongInt = (50, 63, 75, 87, 100, 113, 125, 150, 200);
begin
  Result := kWidths[Width];
end;

{ upright, italic, oblique }
function FcSlant(Slant: TSkFontSlant): LongInt;
const kSlants: array[TSkFontSlant] of LongInt = (0, 100, 110);
begin
  Result := kSlants[Slant];
end;

{ how far A is from Wanted: the slant counts most and the width least }
function Distance(const A, Wanted: TSkFontStyle): LongInt;
begin
  { so far apart that a lesser one can never make up for the one before }
  Result := Abs(FcSlant(A.Slant) - FcSlant(Wanted.Slant)) * 1000000
    + Abs(FcWeight(A.Weight) - FcWeight(Wanted.Weight)) * 1000
    + Abs(FcWidth(A.Width) - FcWidth(Wanted.Width));
end;

{ with small letters, as far as they are in ASCII }
function KeyOf(const Name: UnicodeString): UnicodeString;
var I: LongInt;
begin
  Result := Name;
  UniqueString(Result);
  for I := 1 to Length(Result) do
    case Result[I] of
      'A'..'Z': Result[I] := WideChar(Ord(Result[I]) + 32);
    end;
end;

{ TSkFontManager }

constructor TSkFontManager.Create(ReadFile: TSkReadFile; ReadPart: TSkReadPart);
begin
  FReadFile := ReadFile;
  FReadPart := ReadPart;
end;

destructor TSkFontManager.Destroy;
var Entry: TEntry;
begin
  { the entries belong to this }
  for Entry in FEntries do Entry.Free;
  inherited;
end;

{ a file may have several faces and named settings }
function TSkFontManager.AddFile(const FileName: RawByteString): Boolean;
var
  Bytes: TBytes;
  I, Instance, Count: LongInt;
  First: TEntry;
  Face, Varied: scoped_refptr<TSkTypeface>;

  { one entry for each of them }
  procedure Add(From: TSkTypeface; const Settings: TVariationSettings);
  var Entry: TEntry;
  begin
    { one entry for each font, whether it was loaded or not }
    Entry := TEntry.Create;
    Entry.FileName := FileName;
    Entry.Index := I;
    Entry.Settings := Settings;
    Entry.First := First;
    Entry.Names := From.FamilyNames;
    { variants have the names of the whole font }
    if Settings = nil then Entry.UniqueNames := From.UniqueNames;
    Entry.Style := From.FontStyle;
    if Assigned(FReadPart) then Entry.Outline.Assign(From);
    Insert(Entry, FEntries, Length(FEntries));
    { the others get the bytes of the file from it }
    if First = nil then First := Entry;
  end;

begin
  First := nil;
  if Assigned(FReadPart) then Bytes := Excerpt(FileName, 0, Count)
  else
  begin
    Bytes := FReadFile(FileName);
    Count := FontCount(Bytes);
  end;
  Result := False;
  if Bytes = nil then Exit;
  { a file can hold several fonts }
  for I := 0 to Count - 1 do
  begin
    { an excerpt is a file with only one }
    if Assigned(FReadPart) then
    begin
      if I > 0 then Bytes := Excerpt(FileName, I, Count);
      Face.Assign(TSkTypeface.Create(Bytes, 0));
    end
    else Face.Assign(TSkTypeface.Create(Bytes, I));
    if not Face.Get.IsValid then Continue;
    Add(Face.Get, nil);
    { such as "Black" }
    for Instance := 0 to Face.Get.Font.Axes.InstanceCount - 1 do
    begin
      Varied := Face.Get.Clone(Face.Get.Font.Axes.Instance(Instance));
      { the one that is as the font itself is there already }
      if Varied.Get <> Face.Get then Add(Varied.Get, Face.Get.Font.Axes.Instance(Instance));
    end;
    Result := True;
  end;
  { the order has to be found again }
  FIsSorted := False;
end;

procedure TSkFontManager.AddAlias(const Name, Family: UnicodeString);
var Alias: TAlias;
begin
  Alias.Key := KeyOf(Name);
  Alias.Family := Family;
  { the last one with a name counts }
  Insert(Alias, FAliases, 0);
end;

procedure TSkFontManager.SetDefaultFamily(const Value: UnicodeString);
begin
  FDefaultFamily := Value;
  FIsSorted := False;
end;

function TSkFontManager.Resolve(const Name: UnicodeString): UnicodeString;
var Alias: TAlias; Key: UnicodeString;
begin
  { names are compared without regard to capitals }
  Key := KeyOf(Name);
  for Alias in FAliases do
    if Alias.Key = Key then Exit(Alias.Family);
  Result := Name;
end;

function TSkFontManager.FamilyIs(Entry: TEntry; const Family: UnicodeString): Boolean;
var Name: UnicodeString;
begin
  { a font can have its name in several languages }
  for Name in Entry.Names do
    if KeyOf(Name) = Family then Exit(True);
  Result := False;
end;

function TSkFontManager.IsLastResort(Entry: TEntry): Boolean;
var Name, Part: UnicodeString;
begin
  for Name in Entry.Names do
    for Part in FLastResorts do
      if Pos(Part, KeyOf(Name)) > 0 then Exit(True);
  Result := False;
end;

procedure TSkFontManager.Sort;
var Ranks: array of LongInt; Rank, I, J: LongInt; Entry: TEntry; Default_: UnicodeString; Normal: TSkFontStyle;
begin
  if FIsSorted then Exit;
  { normal fonts first, and those of the default family before all others }
  Default_ := KeyOf(FDefaultFamily);
  Normal := TSkFontStyle.Create(kSkNormalWeight, kSkNormalWidth, kUprightSlant);
  Ranks := nil;
  SetLength(Ranks, Length(FEntries));
  SetLength(FSorted, Length(FEntries));
  for I := 0 to High(FEntries) do
  begin
    Entry := FEntries[I];
    Rank := Distance(Entry.Style, Normal);
    { one high bit puts all others behind }
    if not FamilyIs(Entry, Default_) then Rank := Rank or 1 shl 30;
    if IsLastResort(Entry) then Rank := Rank or 1 shl 29;
    { of those that are as good, the first stays before }
    J := I;
    while (J > 0) and (Ranks[J - 1] > Rank) do
    begin
      Ranks[J] := Ranks[J - 1];
      FSorted[J] := FSorted[J - 1];
      Dec(J);
    end;
    { now it has its place }
    Ranks[J] := Rank;
    FSorted[J] := Entry;
  end;
  FIsSorted := True;
end;

{ the face of an entry, which stays loaded }
function TSkFontManager.OutlineOf(Entry: TEntry): TSkTypeface;
begin
  if Entry.Outline.IsSet then Result := Entry.Outline.Get else Result := Load(Entry);
end;

function TSkFontManager.Excerpt(const FileName: RawByteString; Index: LongInt; out Count: LongInt): TBytes;
const
  kCollectionTag = $74746366;
  kRecordSize = 16;
  { more is not believed }
  kMostTables = 200;
  kMostBytes = 16 * 1024 * 1024;
var
  Head, Directory, Table: TBytes;
  Start, Size, I, J, Kept, Tables: LongInt;
  Offset: Int64;

  function U32(const Bytes: TBytes; At: LongInt): LongWord;
  begin
    if At + 4 > Length(Bytes) then Exit(0);
    Result := LongWord(Bytes[At]) shl 24 or LongWord(Bytes[At + 1]) shl 16 or LongWord(Bytes[At + 2]) shl 8 or
      Bytes[At + 3];
  end;

  procedure Put32(At: LongInt; Value: LongWord);
  begin
    Result[At] := Value shr 24;
    Result[At + 1] := Value shr 16 and 255;
    Result[At + 2] := Value shr 8 and 255;
    Result[At + 3] := Value and 255;
  end;

  function IsWanted(Tag: LongWord): Boolean;
  const
    kWanted: array[0..9] of string[4] = ('head', 'hhea', 'maxp', 'OS/2', 'post', 'name', 'cmap', 'fvar', 'avar',
      'STAT');
  var
    Name: string[4];
  begin
    for Name in kWanted do
      if Tag = LongWord(Ord(Name[1])) shl 24 or LongWord(Ord(Name[2])) shl 16 or LongWord(Ord(Name[3])) shl 8 or
        Ord(Name[4]) then Exit(True);
    Result := False;
  end;

begin
  Result := nil;
  Count := 1;
  Head := FReadPart(FileName, 0, 12);
  Offset := 0;
  if U32(Head, 0) = kCollectionTag then
  begin
    Count := U32(Head, 8);
    if (Count < 0) or (Count > 1000) then Count := 0;
    if Index >= Count then Exit;
    Offset := U32(FReadPart(FileName, 12 + 4 * Index, 4), 0);
    Head := FReadPart(FileName, Offset, 12);
  end;
  if Length(Head) < 12 then Exit;
  Tables := Head[4] shl 8 or Head[5];
  if (Tables = 0) or (Tables > kMostTables) then Exit;
  Directory := FReadPart(FileName, Offset + 12, Tables * kRecordSize);
  if Length(Directory) < Tables * kRecordSize then Exit;
  { how large it becomes }
  Kept := 0;
  Size := 0;
  for I := 0 to Tables - 1 do
    if IsWanted(U32(Directory, I * kRecordSize)) and (U32(Directory, I * kRecordSize + 12) <= kMostBytes) then
    begin
      Inc(Kept);
      Inc(Size, LongInt(U32(Directory, I * kRecordSize + 12)));
    end;
  Start := 12 + Kept * kRecordSize;
  SetLength(Result, Start + Size);
  Move(Head[0], Result[0], 12);
  Result[4] := 0;
  Result[5] := Kept;
  J := 0;
  for I := 0 to Tables - 1 do
    if IsWanted(U32(Directory, I * kRecordSize)) and (U32(Directory, I * kRecordSize + 12) <= kMostBytes) then
    begin
      Table := FReadPart(FileName, U32(Directory, I * kRecordSize + 8), U32(Directory, I * kRecordSize + 12));
      Move(Directory[I * kRecordSize], Result[12 + J * kRecordSize], kRecordSize);
      Put32(12 + J * kRecordSize + 8, Start);
      Put32(12 + J * kRecordSize + 12, Length(Table));
      if Table <> nil then Move(Table[0], Result[Start], Length(Table));
      Inc(Start, Length(Table));
      Inc(J);
    end;
end;

function TSkFontManager.Load(Entry: TEntry): TSkTypeface;
var Face: TSkTypeface; Bytes: TBytes;
begin
  { loaded only once it is needed }
  if not Entry.Typeface.IsSet then
  begin
    { the file is there only once }
    if Entry.First = nil then Bytes := FReadFile(Entry.FileName) else Bytes := Load(Entry.First).Font.Bytes;
    Face := TSkTypeface.Create(Bytes, Entry.Index, Entry.Settings);
    { a file that is gone meanwhile stays an empty font }
    Entry.Typeface.Assign(Face);
  end;
  Result := Entry.Typeface.Get;
end;

function TSkFontManager.Match(const Family: UnicodeString; const Style: TSkFontStyle): TEntry;
var Entry: TEntry; Best, D: LongInt; Key: UnicodeString;
begin
  { the one that is nearest in style }
  Result := nil;
  Best := MaxInt;
  Key := KeyOf(Family);
  { every font of that family }
  for Entry in FEntries do
  begin
    if not FamilyIs(Entry, Key) then Continue;
    D := Distance(Entry.Style, Style);
    { not better than what was found }
    if D >= Best then Continue;
    Best := D;
    Result := Entry;
  end;
end;

{ for local() in styles, which names one font exactly }
function TSkFontManager.MatchUniqueName(const Name: UnicodeString): TSkTypeface;
var Entry: TEntry; Known, Key: UnicodeString;
begin
  Key := KeyOf(Name);
  for Entry in FEntries do
    for Known in Entry.UniqueNames do
      if KeyOf(Known) = Key then Exit(Load(Entry));
  Result := nil;
end;

function TSkFontManager.MatchFamilyStyle(const Family: UnicodeString; const Style: TSkFontStyle): TSkTypeface;
var Entry: TEntry; Key: UnicodeString;
begin
  { the name itself, or what it stands for }
  Entry := Match(Resolve(Family), Style);
  if Entry = nil then
  begin
    Key := KeyOf(Family);
    { a general name without an alias of its own }
    if (Key = '') or (Key = 'sans') or (Key = 'serif') or (Key = 'monospace') then
      Entry := Match(FDefaultFamily, Style);
  end;
  if Entry = nil then Result := nil else Result := Load(Entry);
end;

type
  TLanguageSample = record
    Languages: RawByteString;
    Letter: LongWord;
    { of the code pages that the font says it is for }
    CodePageBit: LongInt;
  end;

const
  { a letter that a font for this language must have }
  kSamples: array[0..22] of TLanguageSample = (
    (Languages: ' ja '; Letter: $3042; CodePageBit: 17),
    (Languages: ' zh zh-cn zh-sg zh-hans '; Letter: $6C49; CodePageBit: 18),
    (Languages: ' zh-tw zh-hk zh-mo zh-hant '; Letter: $6F22; CodePageBit: 20),
    (Languages: ' ko '; Letter: $AC00; CodePageBit: 19),
    (Languages: ' ar fa ur ps ug '; Letter: $0628; CodePageBit: -1),
    (Languages: ' he yi '; Letter: $05D0; CodePageBit: -1),
    (Languages: ' hi mr ne sa '; Letter: $0915; CodePageBit: -1),
    (Languages: ' pa '; Letter: $0A15; CodePageBit: -1),
    (Languages: ' gu '; Letter: $0A95; CodePageBit: -1),
    (Languages: ' or '; Letter: $0B15; CodePageBit: -1),
    (Languages: ' ta '; Letter: $0B95; CodePageBit: -1),
    (Languages: ' te '; Letter: $0C15; CodePageBit: -1),
    (Languages: ' kn '; Letter: $0C95; CodePageBit: -1),
    (Languages: ' ml '; Letter: $0D15; CodePageBit: -1),
    (Languages: ' si '; Letter: $0D9A; CodePageBit: -1),
    (Languages: ' bn as '; Letter: $0995; CodePageBit: -1),
    (Languages: ' th '; Letter: $0E01; CodePageBit: -1),
    (Languages: ' lo '; Letter: $0E81; CodePageBit: -1),
    (Languages: ' km '; Letter: $1780; CodePageBit: -1),
    (Languages: ' my '; Letter: $1000; CodePageBit: -1),
    (Languages: ' bo dz '; Letter: $0F40; CodePageBit: -1),
    (Languages: ' am ti '; Letter: $1200; CodePageBit: -1),
    (Languages: ' und-zsye '; Letter: $1F1E6; CodePageBit: -1));

{ the entry of kSamples for it, or -1 for a language that is written with letters that most fonts have }
function SampleOf(const Language: RawByteString): LongInt;
var Name: RawByteString;
begin
  Name := LowerCase(Language);
  while Name <> '' do
  begin
    { the whole name, and then without its last part, such as zh for zh-tw }
    for Result := 0 to High(kSamples) do
      if Pos(' ' + Name + ' ', kSamples[Result].Languages) > 0 then Exit;
    SetLength(Name, LastDelimiter('-', Name) - 1);
  end;
  Result := -1;
end;

function TSkFontManager.IsForLanguage(Entry: TEntry; const Language: RawByteString): Boolean;
var Sample: LongInt; Face: TSkTypeface;
begin
  { one letter tells whether it is made for the language }
  Sample := SampleOf(Language);
  Face := OutlineOf(Entry);
  { many fonts have a few black pictures. Those that are asked for here are the coloured ones }
  if (Sample = High(kSamples)) and (Pos(UnicodeString('emoji'), KeyOf(Face.FamilyName)) = 0) then
    Exit(False);
  if Sample < 0 then Exit(Face.UnicharToGlyph(Ord('a')) <> 0);
  Result := Face.UnicharToGlyph(kSamples[Sample].Letter) <> 0;
  { Chinese and Japanese share letters, so the font has to say it too }
  if Result and (kSamples[Sample].CodePageBit >= 0) then
    Result := Face.Table('OS/2').U32(78) shr kSamples[Sample].CodePageBit and 1 <> 0;
end;

{ any font is better than none }
function TSkFontManager.MatchAny(const Style: TSkFontStyle): TSkTypeface;
begin
  Result := MatchFamilyStyle(FDefaultFamily, Style);
  if (Result = nil) and (FEntries <> nil) then Result := Load(FEntries[0]);
end;

function TSkFontManager.MatchCharacter(C: LongWord; const Language: RawByteString): TSkTypeface;
var Entry: TEntry;
begin
  Sort;
  { the first font for the language goes before all others }
  if SampleOf(Language) >= 0 then
    for Entry in FSorted do
      if IsForLanguage(Entry, Language) then
      begin
        { only if it has the character as well }
        if OutlineOf(Entry).UnicharToGlyph(C) <> 0 then Exit(Load(Entry));
        Break;
      end;
  { any other one that has it }
  for Entry in FSorted do
    if OutlineOf(Entry).UnicharToGlyph(C) <> 0 then Exit(Load(Entry));
  Result := nil;
end;

function TSkFontManager.GetFamilyNames: TArray<UnicodeString>;
var Entry: TEntry; Name, Known: UnicodeString; IsNew: Boolean;
begin
  Result := nil;
  for Entry in FEntries do
  begin
    if Entry.Names = nil then Continue;
    { the first name of each, but only once }
    Name := Entry.Names[0];
    IsNew := True;
    for Known in Result do IsNew := IsNew and (Known <> Name);
    if IsNew then Insert(Name, Result, Length(Result));
  end;
end;

end.
