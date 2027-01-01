{ blaise - the browser:
    blaise [ADDRESS or FILE or FOLDER]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program blaise;

{$mode delphi}{$H+}
{$ifdef WINDOWS}
{ else Windows would open a window for text beside it }
{$apptype gui}
{$endif}

uses
  SysUtils, blaise.platform, blaise.window, ui.platform_window, blink.heap, blink.core_initializer, blink.dom_window,
  blink.page_layout, network.url_loader, components.autocomplete_input, chrome.browser, chrome.profile,
  chrome.system_fonts, content.page_process, net.filename_util, base.allocator.small_blocks;

{ What is to be opened first. A name that is there on this computer counts as that, also if it is written from the
  folder in which the program is started. All else is what somebody could write into the line with the address. }
function FirstAddress: RawByteString;
var
  Asked, Name: RawByteString;
begin
  if ParamCount = 0 then Exit('');
  {$ifdef WINDOWS}
  { Windows gives it in the letters of the country }
  Asked := UTF8Encode(UnicodeString(ParamStr(1)));
  {$else}
  Asked := ParamStr(1);
  {$endif}
  Name := PlatformFullName(Asked);
  if Name <> '' then Exit(FilePathToFileURL(Name).Spec);
  Result := AddressFor(UTF8Decode(Asked));
end;

var
  Window: TPlatformWindow;
  Browser: TBrowser;
  Why, Roots, Profile: RawByteString;
begin
  { blocks of up to 512 bytes come from a manager of their own from now on }
  UseSmallBlocks;
  { the same program is started once more for the pages of each site }
  RunIfPageProcess;
  Window := OpenWindow('BLAISE', 1000, 700, Why);
  if Window = nil then
  begin
    WriteLn(ErrOutput, 'blaise: ', Why);
    Halt(1);
  end;
  InitializeCore;
  PrepareFontManager := FindSystemFonts;
  StartNetwork(kUserAgent);
  NetworkContext.Cache.MaxSize := RoomForStore;
  if PlatformFile(PlatformEnv('BLAISE_ROOTS'), 100 * 1024 * 1024, Roots) then
    NetworkContext.Session.TrustStore.AddTrustedRootsFromPEM(Roots);
  { what was remembered the last time. BLAISE_PROFILE is another folder for that, or "none" }
  Profile := PlatformEnv('BLAISE_PROFILE');
  if Profile = '' then Profile := PlatformProfileFolder;
  if Profile <> 'none' then OpenProfile(Profile);
  Browser := TBrowser.Create(Window);
  Browser.AddTab(FirstAddress);
  Browser.Run;
end.
