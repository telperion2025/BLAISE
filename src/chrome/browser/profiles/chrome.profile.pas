{ chrome.profile - what the browser remembers until the next time: cookies, and what pages have put into localStorage.
  For the same purpose as chrome/browser/profiles of Chromium 150.0.7871.323, but nothing is taken from there.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The folder has the file "Cookies", and in "Local Storage" one file for each origin. All of them are texts. What has
  changed is written half a minute later, as in Chromium, and when the program ends. If two of these programs run at the
  same time, the one that writes last wins. }
unit chrome.profile;

{$mode delphi}{$H+}

interface

uses
  blink.v8_binding;

{ Looks at the folder, and loads the cookies. Nothing is remembered as long as nobody calls this. False if there is no
  such folder and none can be made. }
function OpenProfile(const Folder: RawByteString): Boolean;
{ Writes what has changed, if it has waited long enough. IsLast: at once. }
procedure SaveProfile(IsLast: Boolean = False);
{ in how many microseconds SaveProfile will have something to do. -1 if nothing has changed }
function TimeToSaveProfile: Int64;
{ Deletes all cookies and all that pages have stored, here and in the folder. }
procedure ForgetProfile;

{ the name of the file for an origin, and what is in it }
function FileOfOrigin(const Origin: UnicodeString): RawByteString;
function TextOfArea(const Keys, Values: TNameArray): RawByteString;
procedure AreaOfText(const Text: RawByteString; out Keys, Values: TNameArray);

implementation

uses
  SysUtils, base.time.time, blaise.platform, net.cookie_monster, net.persistent_cookie_store, blink.cookie_jar,
  blink.dom_window_storage;

const
  kCommitInterval = 30 * 1000 * 1000;
  kLargest = 256 * 1024 * 1024;
  kFirstLine = 'BLAISE storage 1'#10;

var
  { '' as long as nothing is remembered }
  ProfileFolder: RawByteString;
  { what CookieMonster.Changes was when the file was written }
  SavedChanges: Int64;
  { when something was first found to have changed, or 0 }
  ChangedAt: Int64;

{ An origin such as https://a.example:81 as a name that every system allows. Small letters, digits, dots and minus signs
  stay, all else becomes _ and the number of the character, so that no two have the same. }
function FileOfOrigin(const Origin: UnicodeString): RawByteString;
var
  C: AnsiChar;
begin
  Result := '';
  for C in UTF8Encode(Origin) do
    if C in ['a'..'z', '0'..'9', '.', '-'] then Result := Result + C
    else Result := Result + '_' + RawByteString(LowerCase(IntToHex(Ord(C), 2)));
end;

{ One line for each text, first the key and then its value. The ends of lines within them are written as %000A. So are
  halves of characters, which a script may store, but which UTF-8 does not have. }
function TextOfArea(const Keys, Values: TNameArray): RawByteString;
var
  Wide: UnicodeString;
  Count: SizeInt;

  procedure Put(C: WideChar);
  begin
    if Count = Length(Wide) then SetLength(Wide, 2 * Count + 256);
    Inc(Count);
    Wide[Count] := C;
  end;

  procedure PutText(const Text: UnicodeString);
  var
    I: SizeInt;
    C, Digit: WideChar;
    IsPlain: Boolean;
  begin
    I := 1;
    while I <= Length(Text) do
    begin
      C := Text[I];
      { two halves that belong together stay }
      if (C >= #$D800) and (C <= #$DBFF) and (I < Length(Text)) and (Text[I + 1] >= #$DC00) and
        (Text[I + 1] <= #$DFFF) then
      begin
        Put(C);
        Put(Text[I + 1]);
        Inc(I, 2);
        Continue;
      end;
      IsPlain := (C >= ' ') and (C <> '%') and ((C < #$D800) or (C > #$DFFF));
      if IsPlain then Put(C)
      else
      begin
        Put('%');
        for Digit in UnicodeString(IntToHex(Ord(C), 4)) do Put(Digit);
      end;
      Inc(I);
    end;
    Put(#10);
  end;

var
  I: LongInt;
begin
  Wide := '';
  Count := 0;
  for I := 0 to High(Keys) do
  begin
    PutText(Keys[I]);
    PutText(Values[I]);
  end;
  SetLength(Wide, Count);
  Result := kFirstLine + UTF8Encode(Wide);
end;

procedure AreaOfText(const Text: RawByteString; out Keys, Values: TNameArray);
var
  Wide: UnicodeString;
  At: SizeInt;

  { False if there is no whole line any more }
  function NextText(out Line: UnicodeString): Boolean;
  var
    Finish, Count: SizeInt;
  begin
    Line := '';
    Finish := At;
    while (Finish <= Length(Wide)) and (Wide[Finish] <> #10) do Inc(Finish);
    Result := Finish <= Length(Wide);
    if not Result then Exit;
    SetLength(Line, Finish - At);
    Count := 0;
    while At < Finish do
    begin
      Inc(Count);
      Line[Count] := Wide[At];
      if (Wide[At] = '%') and (At + 4 < Finish) then
      begin
        Line[Count] := WideChar(StrToIntDef('$' + string(Copy(Wide, At + 1, 4)), $FFFD));
        Inc(At, 4);
      end;
      Inc(At);
    end;
    SetLength(Line, Count);
    At := Finish + 1;
  end;

var
  Key, Value: UnicodeString;
  Count: LongInt;
begin
  Keys := nil;
  Values := nil;
  if Copy(Text, 1, Length(kFirstLine)) <> kFirstLine then Exit;
  Wide := UTF8Decode(Copy(Text, Length(kFirstLine) + 1, MaxInt));
  At := 1;
  Count := 0;
  while NextText(Key) and NextText(Value) do
  begin
    if Count = Length(Keys) then
    begin
      SetLength(Keys, 2 * Count + 16);
      SetLength(Values, 2 * Count + 16);
    end;
    Keys[Count] := Key;
    Values[Count] := Value;
    Inc(Count);
  end;
  SetLength(Keys, Count);
  SetLength(Values, Count);
end;

function StorageFolder: RawByteString;
begin
  Result := ProfileFolder + '/Local Storage';
end;

{ Only what has an address that stays the same is remembered. }
function IsKept(const Origin: UnicodeString): Boolean;
begin
  Result := (Copy(Origin, 1, 7) = 'http://') or (Copy(Origin, 1, 8) = 'https://') or
    (Origin = 'file://');
end;

procedure LoadArea(const Origin: UnicodeString; out Keys, Values: TNameArray);
var
  Text: RawByteString;
begin
  Keys := nil;
  Values := nil;
  if IsKept(Origin) and PlatformFile(StorageFolder + '/' + FileOfOrigin(Origin), kLargest, Text) then
    AreaOfText(Text, Keys, Values);
end;

procedure SaveArea(const Origin: UnicodeString; const Keys, Values: TNameArray);
begin
  if not IsKept(Origin) then Exit;
  { the name of the file tells that somebody was there, so it does not stay for nothing }
  if Keys = nil then PlatformDeleteFile(StorageFolder + '/' + FileOfOrigin(Origin))
  else PlatformWriteFile(StorageFolder + '/' + FileOfOrigin(Origin), TextOfArea(Keys, Values));
end;

function OpenProfile(const Folder: RawByteString): Boolean;
var
  Text: RawByteString;
begin
  if (Folder = '') or not PlatformMakeFolder(Folder, True) then Exit(False);
  ProfileFolder := Folder;
  if not PlatformMakeFolder(StorageFolder, True) then
  begin
    ProfileFolder := '';
    Exit(False);
  end;
  if PlatformFile(ProfileFolder + '/Cookies', kLargest, Text) then
    CookieMonster.Load(CookiesOfText(Text, TTime.Now));
  SavedChanges := CookieMonster.Changes;
  ChangedAt := 0;
  LoadLocalArea := LoadArea;
  Result := True;
end;

function IsProfileChanged: Boolean;
begin
  Result := (ProfileFolder <> '') and ((CookieMonster.Changes <> SavedChanges) or HasLocalStorageChanges);
end;

function TimeToSaveProfile: Int64;
begin
  if not IsProfileChanged then Exit(-1);
  if ChangedAt = 0 then ChangedAt := PlatformMicros;
  Result := ChangedAt + kCommitInterval - PlatformMicros;
  if Result < 0 then Result := 0;
end;

procedure SaveProfile(IsLast: Boolean);
begin
  if not IsProfileChanged or not IsLast and (TimeToSaveProfile <> 0) then Exit;
  ChangedAt := 0;
  if CookieMonster.Changes <> SavedChanges then
  begin
    { If the disk is full, the next change tries it again. }
    SavedChanges := CookieMonster.Changes;
    PlatformWriteFile(ProfileFolder + '/Cookies', TextOfCookies(CookieMonster.Cookies, TTime.Now));
  end;
  SaveLocalStorage(SaveArea);
end;

procedure ForgetProfile;
var
  Entry: TPlatformName;
begin
  CookieMonster.DeleteAll;
  ClearLocalStorage;
  if ProfileFolder = '' then Exit;
  PlatformDeleteFile(ProfileFolder + '/Cookies');
  for Entry in PlatformFolder(StorageFolder) do
    if not Entry.IsFolder then PlatformDeleteFile(StorageFolder + '/' + Entry.Name);
  SavedChanges := CookieMonster.Changes;
  ChangedAt := 0;
end;

end.
