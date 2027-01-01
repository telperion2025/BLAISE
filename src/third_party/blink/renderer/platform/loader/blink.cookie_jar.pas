{ blink.cookie_jar - the cookies of all pages. In place of Chromium 150's
  third_party/blink/renderer/core/loader/cookie_jar.cc and of the service that keeps them. Copyright 2020 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: the page and the network are in one process, so both ask net.cookie_monster directly. It has
  the rules; what is here only says who asks. }
unit blink.cookie_jar;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  url.gurl, net.cookie_monster;

type
  { Who wants something from an address. All of them may be left out: then it is the browser itself. }
  TCookieAsker = record
    { the page in the address line. Not valid if there is one of another site between that page and the one that asks }
    TopPage: TGURL;
    { the site of the page in the address line, for cookies that are kept apart. '' if there is none }
    TopSite: RawByteString;
    { the page that asks, or its origin }
    Initiator: TGURL;
    { the answer will be the page in the address line }
    IsMainFrame: Boolean;
    { there is a page, and not only the browser }
    IsPage: Boolean;
    { It has nothing to do with cookies, but with who asks: the page is a file of this computer, or the person has asked
      for one. Nobody else gets anything from a file: address. }
    IsOfFile: Boolean;
  end;

{ Those for a request, as in the header Cookie. }
function CookiesFor(const Url: TGURL; const Method: RawByteString; const Asker: TCookieAsker): RawByteString;
{ One of an answer, as in the header Set-Cookie. ServerDate: the header Date, or '' }
procedure TakeCookie(const Url: TGURL; const Line, ServerDate: RawByteString; const Asker: TCookieAsker);
{ document.cookie of a page: without those that scripts may not see }
function CookiesForScript(const Page: TGURL; const Asker: TCookieAsker): RawByteString;
procedure TakeCookieOfScript(const Page: TGURL; const Line: RawByteString; const Asker: TCookieAsker);

var
  { In a page process, which has no cookies: these ask the browser. nil in the browser itself }
  OnCookiesForScript: function(const Page: TGURL; const Asker: TCookieAsker): RawByteString;
  OnTakeCookieOfScript: procedure(const Page: TGURL; const Line: RawByteString; const Asker: TCookieAsker);
  { all of them }
  CookieMonster: TCookieMonster;

implementation

uses
  base.time.time;

function CookiesFor(const Url: TGURL; const Method: RawByteString; const Asker: TCookieAsker): RawByteString;
var
  Options: TCookieOptions;
begin
  Options.ExcludeHttpOnly := False;
  Options.PartitionKey := Asker.TopSite;
  { What the browser itself wants is never from another site. }
  if not Asker.IsPage then
    Options.Context := sscStrict
  else
    Options.Context := ComputeSameSiteContextForRequest(Method, Url, Asker.TopPage, Asker.Initiator, Asker.IsMainFrame);
  if Asker.IsMainFrame then
    Options.PartitionKey := SiteOf(Url);
  Result := BuildCookieLine(CookieMonster.GetCookies(Url, Options));
end;

procedure TakeCookie(const Url: TGURL; const Line, ServerDate: RawByteString; const Asker: TCookieAsker);
var
  Options: TCookieOptions;
begin
  Options.ExcludeHttpOnly := False;
  Options.PartitionKey := Asker.TopSite;
  if not Asker.IsPage then
    Options.Context := sscLax
  else
    Options.Context := ComputeSameSiteContextForResponse(Url, Asker.TopPage, Asker.Initiator, Asker.IsMainFrame);
  if Asker.IsMainFrame then
    Options.PartitionKey := SiteOf(Url);
  CookieMonster.SetCookie(Url, Line, Options, ParseCookieExpirationTime(ServerDate));
end;

function CookiesForScript(const Page: TGURL; const Asker: TCookieAsker): RawByteString;
var
  Options: TCookieOptions;
begin
  if Assigned(OnCookiesForScript) then Exit(OnCookiesForScript(Page, Asker));
  Options.ExcludeHttpOnly := True;
  Options.PartitionKey := Asker.TopSite;
  { Even if somebody has come to the page by a link, its scripts are its own. }
  Options.Context := ComputeSameSiteContextForScriptGet(Page, Asker.TopPage, Page);
  Result := BuildCookieLine(CookieMonster.GetCookies(Page, Options));
end;

procedure TakeCookieOfScript(const Page: TGURL; const Line: RawByteString; const Asker: TCookieAsker);
var
  Options: TCookieOptions;
begin
  if Assigned(OnTakeCookieOfScript) then
  begin
    OnTakeCookieOfScript(Page, Line, Asker);
    Exit;
  end;
  Options.ExcludeHttpOnly := True;
  Options.PartitionKey := Asker.TopSite;
  Options.Context := ComputeSameSiteContextForScriptSet(Page, Asker.TopPage);
  CookieMonster.SetCookie(Page, Line, Options, Default(TTime));
end;

initialization
  CookieMonster := TCookieMonster.Create;
finalization
  CookieMonster.Free;
end.
