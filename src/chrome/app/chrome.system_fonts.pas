{ chrome.system_fonts: finds the fonts that the computer has, and tells the browser which of them stand for the names
  that pages use.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  In Chromium the system does this: fontconfig on Linux, Core Text on macOS and DirectWrite on Windows. Here it is the
  same everywhere. Each system only names the folders that it keeps fonts in (PlatformFontFolders), and every font file
  in them is looked at. Only the parts of a file with its names and its list of characters are read for that. All of a
  file is read when a page first uses the font.

  Pages ask for Arial, Times New Roman and Courier New more than for any other font, and many computers do not have
  them. There are free fonts whose letters have exactly the same widths, which were made to stand in for them. The table
  below names them, best first, as the rules of fontconfig do on a Linux system. }
unit chrome.system_fonts;

{$mode delphi}{$H+}

interface

{ Looks through the folders and makes what it finds the fonts of all pages. Needs the core of Blink to be ready. }
procedure FindSystemFonts;
{ Is it one of the files that FindSystemFonts has found? }
function IsSystemFontFile(const Name: RawByteString): Boolean;
{ Count bytes of a file from Offset on, or all of it if Count is negative }
function ReadFontFile(const Name: RawByteString; Offset: Int64; Count: LongInt): RawByteString;

var
  { In a page process, which reads no files: it asks the browser, which calls ReadFontFile. nil in the browser itself }
  OnReadFontFile: function(const Name: RawByteString; Offset: Int64; Count: LongInt): RawByteString;

implementation

uses
  SysUtils, blaise.platform, base.strings.string_view, blink.atomic_string, blink.font_cache, blink.string_functions,
  skia.font_manager;

const
  { folders within folders are followed this deep. A link to an outer folder would otherwise never end }
  kDeepest = 6;
  { no font is as large as this }
  kLargestFile = 200 * 1024 * 1024;

type
  { a name, and the families that may stand for it, best first, with | between them }
  TStandIn = record
    Name, Families: UnicodeString;
  end;

const
  kSans = 'Arial|Liberation Sans|Arimo|Helvetica|Helvetica Neue|Nimbus Sans|FreeSans|DejaVu Sans|Noto Sans|' +
    'Segoe UI|Roboto|Ubuntu';
  kSerif = 'Times New Roman|Liberation Serif|Tinos|Times|Nimbus Roman|FreeSerif|DejaVu Serif|Noto Serif|Georgia';
  kMono = 'Courier New|Liberation Mono|Cousine|Courier|Nimbus Mono PS|FreeMono|DejaVu Sans Mono|Noto Sans Mono|' +
    'Menlo|Consolas';
  kStandIns: array[0..23] of TStandIn = (
    (Name: 'Arial'; Families: kSans),
    (Name: 'Helvetica'; Families: kSans),
    (Name: 'sans-serif'; Families: kSans),
    (Name: 'sans serif'; Families: kSans),
    (Name: 'Arial Narrow'; Families: 'Liberation Sans Narrow|Nimbus Sans Narrow'),
    (Name: 'Times New Roman'; Families: kSerif),
    (Name: 'Times'; Families: kSerif),
    (Name: 'serif'; Families: kSerif),
    (Name: 'Courier New'; Families: kMono),
    (Name: 'Courier'; Families: kMono),
    (Name: 'mono'; Families: kMono),
    (Name: 'monospace'; Families: 'DejaVu Sans Mono|Menlo|Consolas|' + kMono),
    (Name: 'Georgia'; Families: 'Gelasio'),
    (Name: 'Calibri'; Families: 'Carlito'),
    (Name: 'Cambria'; Families: 'Caladea'),
    (Name: 'Verdana'; Families: 'DejaVu Sans'),
    (Name: 'cursive'; Families: 'Comic Sans MS|Comic Neue|Apple Chancery|Z003|URW Chancery L'),
    (Name: 'fantasy'; Families: 'Impact|Papyrus'),
    (Name: 'emoji'; Families: 'Noto Color Emoji|Apple Color Emoji|Segoe UI Emoji'),
    (Name: 'math'; Families: 'Latin Modern Math|STIX Two Math|Cambria Math|DejaVu Math TeX Gyre'),
    { the font of the browser's own controls }
    (Name: 'sans'; Families: 'Segoe UI|Helvetica Neue|Cantarell|Ubuntu|Noto Sans|DejaVu Sans|' + kSans),
    (Name: 'system-ui'; Families: 'Segoe UI|Helvetica Neue|Cantarell|Ubuntu|Noto Sans|DejaVu Sans|' + kSans),
    (Name: 'Menlo'; Families: 'DejaVu Sans Mono'),
    (Name: 'Consolas'; Families: 'Inconsolata')
  );

var
  { all that were found }
  FontFiles: array of RawByteString;

function IsSystemFontFile(const Name: RawByteString): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(FontFiles) do
    if FontFiles[I] = Name then Exit(True);
  Result := False;
end;

function ReadFontFile(const Name: RawByteString; Offset: Int64; Count: LongInt): RawByteString;
begin
  if Assigned(OnReadFontFile) then Exit(OnReadFontFile(Name, Offset, Count));
  Result := '';
  if Count >= 0 then PlatformFilePart(Name, Offset, Count, Result)
  else PlatformFile(Name, kLargestFile, Result);
end;

{ all of a file, for a font that is used }
function ReadFile(const Name: RawByteString): TBytes;
var
  Text: RawByteString;
begin
  Result := nil;
  Text := ReadFontFile(Name, 0, -1);
  SetLength(Result, Length(Text));
  if Text <> '' then Move(Text[1], Result[0], Length(Text));
end;

{ a part of it, to find out what it is }
function ReadPart(const Name: RawByteString; Offset: Int64; Count: LongInt): TBytes;
var
  Text: RawByteString;
begin
  Result := nil;
  Text := ReadFontFile(Name, Offset, Count);
  SetLength(Result, Length(Text));
  if Text <> '' then Move(Text[1], Result[0], Length(Text));
end;

{ TrueType and OpenType, alone or several in one file }
function IsFontFile(const Name: RawByteString): Boolean;
var
  Ending: RawByteString;
begin
  Ending := LowerCase(Copy(Name, Length(Name) - 3, 4));
  Result := (Ending = '.ttf') or (Ending = '.otf') or (Ending = '.ttc') or (Ending = '.otc');
end;

{ Every font in the folder and in those within it. The order in which a system lists files says nothing, so they are
  taken by name: the same computer then always chooses the same fonts. }
procedure AddFolder(Manager: TSkFontManager; const Folder: RawByteString; Depth: LongInt);
var
  Names: TPlatformNames;
  I: LongInt;

  { By the name, from First to Last. The one in the middle parts the smaller from the larger ones. A folder may have
    thousands of files, so each must not be compared with all others. }
  procedure Sort(First, Last: LongInt);
  var
    Middle: RawByteString;
    Other: TPlatformName;
    I, J: LongInt;
  begin
    while First < Last do
    begin
      I := First;
      J := Last;
      Middle := Names[First + (Last - First) div 2].Name;
      repeat
        while Names[I].Name < Middle do Inc(I);
        while Names[J].Name > Middle do Dec(J);
        if I <= J then
        begin
          Other := Names[I];
          Names[I] := Names[J];
          Names[J] := Other;
          Inc(I);
          Dec(J);
        end;
      until I > J;
      Sort(First, J);
      First := I;
    end;
  end;

begin
  Names := PlatformFolder(Folder);
  Sort(0, High(Names));
  for I := 0 to High(Names) do
    if Names[I].IsFolder then
    begin
      if Depth < kDeepest then AddFolder(Manager, Folder + '/' + Names[I].Name, Depth + 1);
    end
    else if IsFontFile(Names[I].Name) then
    begin
      Manager.AddFile(Folder + '/' + Names[I].Name);
      Insert(Folder + '/' + Names[I].Name, FontFiles, Length(FontFiles));
    end;
end;

{ whether one of the families that were found has this name }
function HasFamily(const Families: TArray<UnicodeString>; const Name: UnicodeString): Boolean;
var
  Family: UnicodeString;
begin
  for Family in Families do
    if ToAsciiLowerString(Family) = ToAsciiLowerString(Name) then Exit(True);
  Result := False;
end;

{ the first of the families with | between them that is there. '' if none is }
function FirstOf(const Families: TArray<UnicodeString>; Wanted: UnicodeString): UnicodeString;
var
  Bar: SizeInt;
begin
  while Wanted <> '' do
  begin
    Bar := Pos(UnicodeString('|'), Wanted);
    if Bar = 0 then Bar := Length(Wanted) + 1;
    Result := Copy(Wanted, 1, Bar - 1);
    if HasFamily(Families, Result) then Exit;
    Delete(Wanted, 1, Bar);
  end;
  Result := '';
end;

procedure FindSystemFonts;
var
  Manager: TSkFontManager;
  Folder: RawByteString;
  Families: TArray<UnicodeString>;
  Found: UnicodeString;
  I: LongInt;
begin
  Manager := TSkFontManager.Create(ReadFile, ReadPart);
  Manager.LastResorts := ['unifont', 'emoji', 'mono'];
  { one that the person names comes first, for a system without fonts of its own }
  Folder := PlatformEnv('BLAISE_FONTS');
  if Folder <> '' then AddFolder(Manager, Folder, 0);
  { those that came with the program }
  Folder := PlatformProgramFolder;
  if Folder <> '' then AddFolder(Manager, Folder + '/fonts', 0);
  for Folder in PlatformFontFolders do AddFolder(Manager, Folder, 0);
  Families := Manager.FamilyNames;
  for I := 0 to High(kStandIns) do
  begin
    { nothing stands in for a font that is there }
    if HasFamily(Families, kStandIns[I].Name) then Continue;
    Found := FirstOf(Families, kStandIns[I].Families);
    if Found <> '' then Manager.AddAlias(kStandIns[I].Name, Found);
  end;
  { for letters whose font the page does not name, and for controls }
  Found := FirstOf(Families, kSans);
  if Found <> '' then Manager.DefaultFamily := Found;
  FontCache.FontManager := Manager;
  FontCache.SystemFontFamily := TAtomicString.Create('sans');
end;

end.
