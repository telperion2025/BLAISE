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
  TCookie = record
    Domain, Path, Name, Value: RawByteString;
    { only for the host itself }
    IsHostOnly, IsSecure, IsHttpOnly, HasExpiry: Boolean;
    Expiry: TTime;
  end;

var
  Cookies: array of TCookie;

function IsWithin(const Host, Domain: RawByteString): Boolean;
begin
  Result := (Host = Domain) or ((Length(Host) > Length(Domain)) and
    (Copy(Host, Length(Host) - Length(Domain), MaxInt) = '.' + Domain));
end;

function PathFits(const Path, Wanted: RawByteString): Boolean;
begin
  Result := (Path = Wanted) or ((Copy(Path, 1, Length(Wanted)) = Wanted) and
    ((Wanted[Length(Wanted)] = '/') or (Path[Length(Wanted) + 1] = '/')));
end;

procedure DropOld;
var
  I: SizeInt;
begin
  for I := High(Cookies) downto 0 do
    if Cookies[I].HasExpiry and (Cookies[I].Expiry <= TTime.Now) then
      Delete(Cookies, I, 1);
end;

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
  HasTime := False;
  HasDay := False;
  HasMonth := False;
  HasYear := False;
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and not (S[I] in ['0'..'9', 'a'..'z', 'A'..'Z', ':']) do
      Inc(I);
    Start := I;
    while (I <= Length(S)) and (S[I] in ['0'..'9', 'a'..'z', 'A'..'Z', ':']) do
      Inc(I);
    Part := LowerCase(Copy(S, Start, I - Start));
    if Part = '' then
      Break;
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
  Result := HasTime and HasDay and HasMonth and HasYear and (E.Year >= 1601);
  if not Result then
    Exit;
  if E.Year > 9999 then
    E.Year := 9999;
  Result := TTime.FromUTCExploded(E, Time);
end;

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
  I := Pos('=', Part);
  K.Name := Trim(Copy(Part, 1, I - 1));
  K.Value := Trim(Copy(Part, I + 1, MaxInt));
  if (K.Name = '') and (K.Value = '') then
    Exit;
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
      if not IsWithin(Url.Host, Part) then
        Exit;
      K.Domain := Part;
      K.IsHostOnly := False;
    end
    else if Key = 'secure' then
      K.IsSecure := True
    else if Key = 'httponly' then
      K.IsHttpOnly := True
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
  if (K.IsHttpOnly and IsFromScript) or (K.IsSecure and not Url.SchemeIs('https')) then
    Exit;
  IsGone := K.HasExpiry and (K.Expiry <= TTime.Now);
  for I := High(Cookies) downto 0 do
    if (Cookies[I].Domain = K.Domain) and (Cookies[I].Name = K.Name) and (Cookies[I].Path = K.Path) and
      (Cookies[I].IsHostOnly = K.IsHostOnly) then
    begin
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
