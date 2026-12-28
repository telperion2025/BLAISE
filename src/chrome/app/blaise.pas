{ blaise - the browser:
    blaise [ADDRESS]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program blaise;

{$mode delphi}{$H+}
{$ifdef WINDOWS}
{ else Windows would open a window for text beside it }
{$apptype gui}
{$endif}

uses
  SysUtils, blaise.platform, blaise.window, ui.platform_window, blink.core_initializer, blink.dom_window,
  blink.page_layout, network.url_loader, components.autocomplete_input, chrome.browser, chrome.profile,
  chrome.system_fonts;

var
  Window: TPlatformWindow;
  Browser: TBrowser;
  Why, Roots, Profile: RawByteString;
begin
  Window := OpenWindow('BLAISE', 1000, 700, Why);
  if Window = nil then
  begin
    WriteLn(ErrOutput, 'blaise: ', Why);
    Halt(1);
  end;
  InitializeCore;
  PrepareFontManager := FindSystemFonts;
  StartNetwork(kUserAgent);
  if PlatformFile(PlatformEnv('BLAISE_ROOTS'), 100 * 1024 * 1024, Roots) then
    NetworkContext.Session.TrustStore.AddTrustedRootsFromPEM(Roots);
  { what was remembered the last time. BLAISE_PROFILE is another folder for that, or "none" }
  Profile := PlatformEnv('BLAISE_PROFILE');
  if Profile = '' then Profile := PlatformProfileFolder;
  if Profile <> 'none' then OpenProfile(Profile);
  Browser := TBrowser.Create(Window);
  if ParamCount > 0 then Browser.AddTab(AddressFor(UTF8Decode(ParamStr(1)))) else Browser.AddTab('');
  Browser.Run;
end.
