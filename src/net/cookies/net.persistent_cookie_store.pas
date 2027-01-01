{ net.persistent_cookie_store - cookies that outlive the program, as a text for a file. For the same purpose as
  net/extras/sqlite/sqlite_persistent_cookie_store.cc of Chromium 150.0.7871.323, but nothing is taken from there.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: Chromium has a data base of SQLite and encrypts the values with a key that the system keeps.
  Here it is one line for each cookie, and the file lies in a folder that others who use the computer cannot open.

  The file begins with a line that says what it is. Each line after that has eleven fields with tabs between them:
  when it was made, when it ends, when it was last used, whether it is secure, whether it is hidden from scripts,
  SameSite, the priority, the domain, the path, the site it is kept apart for, and the name. The value is the twelfth. }
unit net.persistent_cookie_store;

{$mode delphi}{$H+}

interface

uses base.time.time, net.cookie_monster;

{ Without those that end with the program, or that have ended already. }
function TextOfCookies(const Cookies: TCookieList; const Now: TTime): RawByteString;
{ Lines that make no sense are left out: a file can be damaged. }
function CookiesOfText(const Text: RawByteString; const Now: TTime): TCookieList;

implementation

uses SysUtils, net.parsed_cookie;

const
  kFirstLine = 'BLAISE cookies 1';
  kFieldCount = 12;

{ Tabs and ends of lines have a meaning in the file, so within a field they are written as %09 and so on. }
function Escaped(const Text: RawByteString): RawByteString;
var
  C: AnsiChar;
begin
  Result := '';
  for C in Text do
    if (C < ' ') or (C = '%') then Result := Result + '%' + RawByteString(IntToHex(Ord(C), 2))
    else Result := Result + C;
end;

function Unescaped(const Text: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := '';
  I := 1;
  while I <= Length(Text) do
  begin
    if (Text[I] = '%') and (I + 2 <= Length(Text)) then
    begin
      Result := Result + AnsiChar(StrToIntDef('$' + string(Copy(Text, I + 1, 2)), Ord('?')));
      Inc(I, 2);
    end
    else Result := Result + Text[I];
    Inc(I);
  end;
end;

function TextOfCookies(const Cookies: TCookieList; const Now: TTime): RawByteString;
var
  Cookie: TCanonicalCookie;

  function Micros(const Time: TTime): RawByteString;
  begin
    Result := RawByteString(IntToStr(Time.ToDeltaSinceWindowsEpoch.InMicroseconds)) + #9;
  end;

  function Number(Value: LongInt): RawByteString;
  begin
    Result := RawByteString(IntToStr(Value)) + #9;
  end;

begin
  Result := kFirstLine + #10;
  for Cookie in Cookies do
    if not Cookie.Expires.is_null and not Cookie.IsExpired(Now) then
      Result := Result + Micros(Cookie.Created) + Micros(Cookie.Expires) + Micros(Cookie.LastAccess) +
        Number(Ord(Cookie.Secure)) + Number(Ord(Cookie.HttpOnly)) + Number(Ord(Cookie.SameSite)) +
        Number(Ord(Cookie.Priority)) + Escaped(Cookie.Domain) + #9 + Escaped(Cookie.Path) + #9 +
        Escaped(Cookie.PartitionKey) + #9 + Escaped(Cookie.Name) + #9 + Escaped(Cookie.Value) + #10;
end;

function CookiesOfText(const Text: RawByteString; const Now: TTime): TCookieList;
var
  Fields: array[0..kFieldCount - 1] of RawByteString;
  Cookie: TCanonicalCookie;
  At, Finish, Count: SizeInt;
  IsRight: Boolean;

  { from At to the next character of that kind, but not beyond the line }
  function NextField: RawByteString;
  var
    Start: SizeInt;
  begin
    Start := At;
    while (At < Finish) and (Text[At] <> #9) do Inc(At);
    Result := Unescaped(Copy(Text, Start, At - Start));
    Inc(At);
  end;

  function Time(Index: LongInt): TTime;
  var
    Value: Int64;
  begin
    IsRight := IsRight and TryStrToInt64(string(Fields[Index]), Value) and (Value > 0);
    if IsRight then Result := TTime.FromDeltaSinceWindowsEpoch(Microseconds(Value)) else Result := Default(TTime);
  end;

  { 0 to Last }
  function Number(Index, Last: LongInt): LongInt;
  begin
    Result := StrToIntDef(string(Fields[Index]), -1);
    if (Result >= 0) and (Result <= Last) then Exit;
    IsRight := False;
    Result := 0;
  end;

begin
  Result := nil;
  if Copy(Text, 1, Length(kFirstLine) + 1) <> kFirstLine + #10 then Exit;
  At := Length(kFirstLine) + 2;
  while At <= Length(Text) do
  begin
    Finish := At;
    while (Finish <= Length(Text)) and (Text[Finish] <> #10) do Inc(Finish);
    { the last line was not written to its end }
    if Finish > Length(Text) then Exit;
    Count := 0;
    while (At <= Finish) and (Count < kFieldCount) do
    begin
      Fields[Count] := NextField;
      Inc(Count);
    end;
    IsRight := (Count = kFieldCount) and (At > Finish);
    At := Finish + 1;
    if not IsRight then Continue;
    Cookie := Default(TCanonicalCookie);
    Cookie.Created := Time(0);
    Cookie.Expires := Time(1);
    Cookie.LastAccess := Time(2);
    Cookie.Secure := Number(3, 1) = 1;
    Cookie.HttpOnly := Number(4, 1) = 1;
    Cookie.SameSite := TCookieSameSite(Number(5, Ord(High(TCookieSameSite))));
    Cookie.Priority := TCookiePriority(Number(6, Ord(High(TCookiePriority))));
    Cookie.Domain := Fields[7];
    Cookie.Path := Fields[8];
    Cookie.PartitionKey := Fields[9];
    Cookie.Name := Fields[10];
    Cookie.Value := Fields[11];
    { each has a domain and a path. Without them it would fit nowhere, or everywhere }
    if IsRight and (Cookie.Domain <> '') and (Cookie.Path <> '') and not Cookie.IsExpired(Now) then
      Insert(Cookie, Result, Length(Result));
  end;
end;

end.
