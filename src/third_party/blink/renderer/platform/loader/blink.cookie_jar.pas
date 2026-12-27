{ blink.cookie_jar - what servers and scripts have asked to be told again. In place of Chromium 150's net/cookies.
  Copyright 2012 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here:
  - They are kept as long as the program runs.
  - Which names belong to registries (com, co.uk) is not known, so a page can set some for a domain that it may not.
  - Neither SameSite nor the prefixes __Secure- and __Host- count. }
unit blink.cookie_jar;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  url.gurl;

{ those for an address, as in the header Cookie. ForScripts: without those that scripts may not see }
function CookiesFor(const Url: TGURL; ForScripts: Boolean = False): RawByteString;
{ one, as in the header Set-Cookie }
procedure TakeCookie(const Url: TGURL; const Line: RawByteString; IsFromScript: Boolean = False);

implementation

uses
  SysUtils, base.time.time;

type
  { One of them, with all that says where it goes. }
  TCookie = record
    { It is sent to this host and those below it, and only for addresses under this path. }
    Domain, Path, Name, Value: RawByteString;
    { IsHostOnly: not to hosts below it. IsSecure: only where nobody can read along. IsHttpOnly: no script sees it.
      Without HasExpiry it lasts as long as the session. }
    IsHostOnly, IsSecure, IsHttpOnly, HasExpiry: Boolean;
    Expiry: TTime;
  end;

var
  Cookies: array of TCookie;

{ Is Host the domain, or below it? www.example.com is below example.com, but badexample.com is not. }
function IsWithin(const Host, Domain: RawByteString): Boolean;
begin
  Result := (Host = Domain) or ((Length(Host) > Length(Domain)) and
    (Copy(Host, Length(Host) - Length(Domain), MaxInt) = '.' + Domain));
end;

{ The same for paths: /a/b is under /a, but /ab is not. }
function PathFits(const Path, Wanted: RawByteString): Boolean;
begin
  Result := (Path = Wanted) or ((Copy(Path, 1, Length(Wanted)) = Wanted) and
    ((Wanted[Length(Wanted)] = '/') or (Path[Length(Wanted) + 1] = '/')));
end;

{ Throws away those whose time is over. }
procedure DropOld;
var
  I: SizeInt;
begin
  for I := High(Cookies) downto 0 do
    if Cookies[I].HasExpiry and (Cookies[I].Expiry <= TTime.Now) then
      Delete(Cookies, I, 1);
end;

{ Goes through all of them, once for each length of a path. }
function CookiesFor(const Url: TGURL; ForScripts: Boolean): RawByteString;
var
  I, Wanted, Longest: SizeInt;
  IsSafe: Boolean;
begin
  Result := '';
  if not Url.IsValid or (Url.Host = '') then
    Exit;
  DropOld;
  IsSafe := Url.SchemeIs('https') or Url.SchemeIs('wss');
  Longest := 0;
  for I := 0 to High(Cookies) do
    if Length(Cookies[I].Path) > Longest then
      Longest := Length(Cookies[I].Path);
  { long paths first, and of those as long as each other the older one }
  for Wanted := Longest downto 1 do
    for I := 0 to High(Cookies) do
      with Cookies[I] do
      begin
        if (Length(Path) <> Wanted) or (IsHostOnly and (Domain <> Url.Host)) or not IsWithin(Url.Host, Domain) or
          not PathFits(Url.Path, Path) or (IsSecure and not IsSafe) or
          (IsHttpOnly and ForScripts) then
          Continue;
        if Result <> '' then
          Result := Result + '; ';
        { One without a name is only its value. }
        if Name <> '' then
          Result := Result + Name + '=';
        Result := Result + Value;
      end;
end;

{ dates as RFC 6265 has them: parts in any order, and much is let through }
function ParseCookieDate(const S: RawByteString; out Time: TTime): Boolean;
const
  kMonths = 'janfebmaraprmayjunjulaugsepoctnovdec';
var
  E: TTime.TExploded;
  HasTime, HasDay, HasMonth, HasYear: Boolean;
  I, Start, N, Place: SizeInt;
  Part: RawByteString;
begin
  E := Default(TTime.TExploded);
  { Each part is known by what it looks like: a time has colons, one or two digits are a day and more a year, and
    letters are a month. Anything else, such as the day of the week, is passed over. }
  HasTime := False;
  HasDay := False;
  HasMonth := False;
  HasYear := False;
  I := 1;
  while I <= Length(S) do
  begin
    { The next part. }
    while (I <= Length(S)) and not (S[I] in ['0'..'9', 'a'..'z', 'A'..'Z', ':']) do
      Inc(I);
    Start := I;
    while (I <= Length(S)) and (S[I] in ['0'..'9', 'a'..'z', 'A'..'Z', ':']) do
      Inc(I);
    Part := LowerCase(Copy(S, Start, I - Start));
    if Part = '' then
      Break;
    { The time: three numbers with colons between them. }
    if not HasTime and (Pos(':', Part) > 0) then
    begin
      N := Pos(':', Part);
      E.Hour := StrToIntDef(Copy(Part, 1, N - 1), -1);
      Delete(Part, 1, N);
      N := Pos(':', Part);
      if N = 0 then
        Exit(False);
      E.Minute := StrToIntDef(Copy(Part, 1, N - 1), -1);
      E.Second := StrToIntDef(Copy(Part, N + 1, MaxInt), -1);
      HasTime := True;
    end
    else if Part[1] in ['0'..'9'] then
    begin
      N := 0;
      Place := 1;
      while (Place <= Length(Part)) and (Place <= 5) and (Part[Place] in ['0'..'9']) do
      begin
        N := N * 10 + Ord(Part[Place]) - Ord('0');
        Inc(Place);
      end;
      if not HasDay and (Place <= 3) then
      begin
        E.day_of_month := N;
        HasDay := True;
      end
      else if not HasYear then
      begin
        { A year with two digits. }
        if (N >= 70) and (N <= 99) then
          Inc(N, 1900)
        else if N < 70 then
          Inc(N, 2000);
        E.Year := N;
        HasYear := True;
      end;
    end
    else if not HasMonth and (Length(Part) >= 3) then
    begin
      N := Pos(Copy(Part, 1, 3), kMonths);
      if (N > 0) and (N mod 3 = 1) then
      begin
        E.Month := N div 3 + 1;
        HasMonth := True;
      end;
    end;
  end;
  { All four have to be there. Before 1601 there are no dates. }
  Result := HasTime and HasDay and HasMonth and HasYear and (E.Year >= 1601);
  if not Result then
    Exit;
  if E.Year > 9999 then
    E.Year := 9999;
  Result := TTime.FromUTCExploded(E, Time);
end;

{ Reads one line and keeps what it says, if whoever sent it may do so. }
procedure TakeCookie(const Url: TGURL; const Line: RawByteString; IsFromScript: Boolean);
var
  K: TCookie;
  Rest, Part, Key: RawByteString;
  I: SizeInt;
  Lifetime: Int64;
  HasMaxAge, IsGone: Boolean;
begin
  if not Url.IsValid or (Url.Host = '') then
    Exit;
  K := Default(TCookie);
  Rest := Line;
  I := Pos(';', Rest);
  if I = 0 then
    I := Length(Rest) + 1;
  Part := Copy(Rest, 1, I - 1);
  Delete(Rest, 1, I);
  { Name and value come first. Without an equals sign it is all value. }
  I := Pos('=', Part);
  K.Name := Trim(Copy(Part, 1, I - 1));
  K.Value := Trim(Copy(Part, I + 1, MaxInt));
  if (K.Name = '') and (K.Value = '') then
    Exit;
  { Without anything else it is only for this host, and for the folder of the address. }
  K.Domain := Url.Host;
  K.IsHostOnly := True;
  K.Path := Url.Path;
  I := Length(K.Path);
  while (I > 1) and (K.Path[I] <> '/') do
    Dec(I);
  if I > 1 then
    Dec(I);
  K.Path := Copy(K.Path, 1, I);
  if (K.Path = '') or (K.Path[1] <> '/') then
    K.Path := '/';
  HasMaxAge := False;
  { Now the attributes, one after the other. Unknown ones do not count. }
  while Rest <> '' do
  begin
    I := Pos(';', Rest);
    if I = 0 then
      I := Length(Rest) + 1;
    Part := Trim(Copy(Rest, 1, I - 1));
    Delete(Rest, 1, I);
    I := Pos('=', Part);
    if I = 0 then
      I := Length(Part) + 1;
    Key := LowerCase(Trim(Copy(Part, 1, I - 1)));
    Part := Trim(Copy(Part, I + 1, MaxInt));
    if Key = 'path' then
    begin
      if (Part <> '') and (Part[1] = '/') then
        K.Path := Part;
    end
    else if Key = 'domain' then
    begin
      Part := LowerCase(Part);
      if (Part <> '') and (Part[1] = '.') then
        Delete(Part, 1, 1);
      if Part = '' then
        Continue;
      { Nobody may set cookies for a stranger. }
      if not IsWithin(Url.Host, Part) then
        Exit;
      K.Domain := Part;
      K.IsHostOnly := False;
    end
    else if Key = 'secure' then
      K.IsSecure := True
    else if Key = 'httponly' then
      K.IsHttpOnly := True
    { Seconds from now, at most 400 days. This counts more than expires. }
    else if (Key = 'max-age') and TryStrToInt64(Part, Lifetime) then
    begin
      if Lifetime > 400 * 86400 then
        Lifetime := 400 * 86400
      else if Lifetime < -1 then
        Lifetime := -1;
      HasMaxAge := True;
      K.HasExpiry := True;
      K.Expiry := TTime.Now + base.time.time.Seconds(Lifetime);
    end
    else if (Key = 'expires') and not HasMaxAge then
      K.HasExpiry := ParseCookieDate(Part, K.Expiry);
  end;
  { A script may not make one that scripts cannot see, and one that needs a safe way has to come over it. }
  if (K.IsHttpOnly and IsFromScript) or (K.IsSecure and not Url.SchemeIs('https')) then
    Exit;
  IsGone := K.HasExpiry and (K.Expiry <= TTime.Now);
  { Is there one of the same name for the same place? Then it is replaced, or taken away if the new one is over already.
    }
  for I := High(Cookies) downto 0 do
    if (Cookies[I].Domain = K.Domain) and (Cookies[I].Name = K.Name) and (Cookies[I].Path = K.Path) and
      (Cookies[I].IsHostOnly = K.IsHostOnly) then
    begin
      { A script may not touch one that it cannot see. }
      if IsFromScript and Cookies[I].IsHttpOnly then
        Exit;
      if IsGone then
        Delete(Cookies, I, 1)
      else
        Cookies[I] := K;
      Exit;
    end;
  if not IsGone then
    Insert(K, Cookies, Length(Cookies));
end;

end.
