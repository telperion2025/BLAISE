{ net.parsed_cookie - takes the line behind Set-Cookie apart: a name and a value, and what
  is said about them.
  Ported from net/cookies/parsed_cookie.cc and cookie_constants.cc, Chromium
  150.0.7871.323.

  The Original Code is mozilla.org code. The Initial Developer of the Original Code is
  Netscape Communications Corporation. Portions created by the Initial Developer are
  Copyright (C) 2003 the Initial Developer. All Rights Reserved. Contributors: Daniel
  Witte, Michiel van Leeuwen. MPL 1.1/GPL 2.0/LGPL 2.1: used here under the LGPL 2.1, see
  licences. Portions copyright 2012 The Chromium Authors (BSD licence, see LICENSE).
  Pascal version copyright (c) 2026 Andrew Christison.

  What is different here: it only reads. What changes a cookie or writes the line again
  is left out, since nothing here needs it. }
unit net.parsed_cookie;

{$mode delphi}{$H+}

interface

uses net.http_util;

const
  kMaxCookieNamePlusValueSize = 4096;
  kMaxCookieAttributeValueSize = 1024;

type
  { Whether it goes along if another site makes the browser ask: always (None), if
    somebody follows a link (Lax), or never (Strict). }
  TCookieSameSite = (cssUnspecified, cssNoRestriction, cssLax, cssStrict);
  { which are thrown away first if a site has too many }
  TCookiePriority = (cpLow, cpMedium, cpHigh);

  TParsedCookie = record
  private
    { the first is the cookie itself }
    FPairs: TNameValues;
    { the last one of that name; -1 if there is none }
    function IndexOf(const Name: RawByteString): SizeInt;
  public
    { False if it is not to be taken }
    function Parse(const Line: RawByteString): Boolean;
    function Name: RawByteString;
    function Value: RawByteString;
    { an attribute with its value, by its name in small letters }
    function Has(const Attribute: RawByteString): Boolean;
    function Get(const Attribute: RawByteString): RawByteString;
    function SameSite: TCookieSameSite;
    function Priority: TCookiePriority;
    function NumberOfAttributes: SizeInt;
  end;

implementation

function HasControlChar(const S: RawByteString): Boolean;
var C: AnsiChar;
begin
  for C in S do
    if (C < ' ') and (C <> #9) or (C = #127) then Exit(True);
  Result := False;
end;

function TParsedCookie.Parse(const Line: RawByteString): Boolean;
var
  I, N, Start, Finish: SizeInt;
  Pair: TNameValue;
  Ch: AnsiChar;
  C: LongInt;
begin
  FPairs := nil;
  Result := False;
  { whoever sends these wants to smuggle in a line of his own }
  for Ch in Line do
    if Ch in [#10, #13, #0] then Exit;
  if Line = '' then Exit;
  I := 1;
  C := 0;
  while I <= Length(Line) do
  begin
    { the name, up to = or ; }
    while (I <= Length(Line)) and (Line[I] in [' ', #9]) do Inc(I);
    if (I > Length(Line)) and (C > 0) then Break;
    Start := I;
    if I > Length(Line) then Start := 1;
    while (I <= Length(Line)) and not (Line[I] in [';', '=']) do Inc(I);
    Finish := I;
    if (I > Length(Line)) or (Line[I] <> '=') then
      if C = 0 then
      begin
        { without = the cookie has only a value }
        Pair.Name := '';
        I := Start;
      end
      else Pair.Name := TrimLWS(Copy(Line, Start, Finish - Start))
    else
    begin
      Pair.Name := TrimLWS(Copy(Line, Start, Finish - Start));
      Inc(I);
    end;
    { the value, up to ; }
    Start := I;
    while (I <= Length(Line)) and (Line[I] <> ';') do Inc(I);
    Pair.Value := TrimLWS(Copy(Line, Start, I - Start));
    { behind the ; }
    Inc(I);
    if HasControlChar(Pair.Name) or HasControlChar(Pair.Value) then
    begin
      FPairs := nil;
      Exit;
    end;
    if C = 0 then
    begin
      if (Pair.Name = '') and (Pair.Value = '') or
        (Length(Pair.Name) + Length(Pair.Value) > kMaxCookieNamePlusValueSize) then Exit;
    end
    else
    begin
      Pair.Name := LowerCase(Pair.Name);
      { one that is too long is as if it were not there }
      if Length(Pair.Value) > kMaxCookieAttributeValueSize then
      begin
        Inc(C);
        Continue;
      end;
    end;
    N := Length(FPairs);
    SetLength(FPairs, N + 1);
    FPairs[N] := Pair;
    Inc(C);
  end;
  Result := FPairs <> nil;
end;

function TParsedCookie.Name: RawByteString;
begin
  Result := FPairs[0].Name;
end;

function TParsedCookie.Value: RawByteString;
begin
  Result := FPairs[0].Value;
end;

function TParsedCookie.IndexOf(const Name: RawByteString): SizeInt;
begin
  Result := High(FPairs);
  while (Result > 0) and (FPairs[Result].Name <> Name) do Dec(Result);
  if Result <= 0 then Result := -1;
end;

function TParsedCookie.Has(const Attribute: RawByteString): Boolean;
begin
  Result := IndexOf(Attribute) > 0;
end;

function TParsedCookie.Get(const Attribute: RawByteString): RawByteString;
var I: SizeInt;
begin
  I := IndexOf(Attribute);
  if I > 0 then Result := FPairs[I].Value else Result := '';
end;

function TParsedCookie.SameSite: TCookieSameSite;
var S: RawByteString;
begin
  S := LowerCase(Get('samesite'));
  if S = 'none' then Result := cssNoRestriction
  else if S = 'lax' then Result := cssLax
  else if S = 'strict' then Result := cssStrict
  else Result := cssUnspecified;
end;

function TParsedCookie.Priority: TCookiePriority;
var S: RawByteString;
begin
  S := LowerCase(Get('priority'));
  if S = 'low' then Result := cpLow
  else if S = 'high' then Result := cpHigh
  else Result := cpMedium;
end;

function TParsedCookie.NumberOfAttributes: SizeInt;
begin
  Result := Length(FPairs) - 1;
end;

end.
