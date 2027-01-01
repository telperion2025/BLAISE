{ net.registry_controlled_domain - which part of a host's name belongs to its
  owner. Names are given out under .com, but also under .co.uk: www.google.com is
  a part of google.com, and www.google.co.uk one of google.co.uk. Whether two
  hosts are of the same owner decides who may see a cookie.
  Ported from net/base/registry_controlled_domains/registry_controlled_domain.h
  and .cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The endings are Mozilla's Public Suffix List, and of three kinds:
    com        names are given out right under it
    *.ck       names are given out under every name in it
    !www.ck    but www.ck is a name that belongs to somebody
  Some are "private": a company gives out names under its own, such as
  github.io, and whoever cares about certificates does not count them.

  What is different here:
  - The original has the list as an automaton of bytes, which is read from the end
    of the name. Here it is one sorted text, in which every ending of the name is
    looked up, the longest first.
  - The last answers are not kept.
  - An address without a registry gives kNoRegistryLength (std::string::npos). }
unit net.registry_controlled_domain;

{$mode delphi}{$H+}

interface

uses url.gurl, url.origin;

type
  { what to do with an ending that is not in the list: count its last part as the
    registry, or not }
  TUnknownRegistryFilter = (EXCLUDE_UNKNOWN_REGISTRIES, INCLUDE_UNKNOWN_REGISTRIES);
  { whether the endings of companies count }
  TPrivateRegistryFilter = (EXCLUDE_PRIVATE_REGISTRIES, INCLUDE_PRIVATE_REGISTRIES);

const
  { there is no host at all }
  kNoRegistryLength = High(SizeInt);

{ The registry and the one part before it: google.co.uk for www.google.co.uk.
  Empty for numbers, for hosts without dots, and for registries themselves. }
function GetDomainAndRegistry(const Host: RawByteString; Filter: TPrivateRegistryFilter): RawByteString; overload;
function GetDomainAndRegistry(const Url: TGURL; Filter: TPrivateRegistryFilter): RawByteString; overload;
function GetDomainAndRegistry(const Origin: TOrigin; Filter: TPrivateRegistryFilter): RawByteString; overload;

{ whether both have the same domain and registry, or are the same host }
function SameDomainOrHost(const Host1, Host2: RawByteString; Filter: TPrivateRegistryFilter): Boolean; overload;
function SameDomainOrHost(const Url1, Url2: TGURL; Filter: TPrivateRegistryFilter): Boolean; overload;
function SameDomainOrHost(const Origin1, Origin2: TOrigin; Filter: TPrivateRegistryFilter): Boolean; overload;

{ How long the registry at the end is: 5 for www.google.co.uk, with a dot at the
  very end if there is one. 0 if the host is a registry itself or has none. }
function GetRegistryLength(const Url: TGURL; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt;
{ the same for a host that is in its canonical form already }
function GetCanonicalHostRegistryLength(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt;
{ the same for whatever somebody has typed: the length is of that }
function PermissiveGetHostRegistryLength(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt; overload;
function PermissiveGetHostRegistryLength(const Host: UnicodeString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt; overload;

function HostHasRegistryControlledDomain(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): Boolean;
{ whether the host is itself something under which names are given out }
function HostIsRegistryIdentifier(const CanonHost: RawByteString; Filter: TPrivateRegistryFilter): Boolean;

{ Another list instead of the real one, in the form of the .inc file; '' brings the
  real one back. }
procedure SetEffectiveTldNamesForTesting(const Names: RawByteString);

implementation

uses
  base.strings.string_view, base.strings.utf_string_conversions, url.url_util, url.url_canon, net.url_util;

{$I net.effective_tld_names.inc}

const
  { what the digit behind a name consists of }
  kExceptionRule = 1;
  kWildcardRule = 2;
  kPrivateRule = 4;

type
  TRegistryLength = record
    Length: SizeInt;
    { the host is itself a registry }
    IsRegistryIdentifier: Boolean;
  end;

  { where a part of a host is as it was typed, and in its canonical form }
  TMappedHostComponent = record
    OriginalBegin, OriginalEnd, CanonicalBegin, CanonicalEnd: SizeInt;
    IsCanonical: Boolean;
  end;

var
  { the list in use }
  Names: RawByteString;

procedure SetEffectiveTldNamesForTesting(const Names: RawByteString);
begin
  net.registry_controlled_domain.Names := Names;
end;

{ Looks up the name of Len bytes at P in the list, by halves. Gives the kind of its
  rule, or -1. }
function LookupRule(P: PAnsiChar; Len: SizeInt): LongInt;
var
  Low, High, Middle, I: SizeInt;
  A, B: AnsiChar;
begin
  if Names = '' then Names := kEffectiveTldNames;
  { the entries from Low to High, both of which are at the beginning of one, or at
    the end of all }
  Low := 1;
  High := System.Length(Names) + 1;
  while Low < High do
  begin
    { from the middle back to where its entry begins }
    Middle := Low + (High - Low) div 2;
    while (Middle > Low) and (Names[Middle - 1] <> ';') do Dec(Middle);
    { compared up to and with the space behind it, which is less than whatever is in
      a name, as the end of a string is }
    I := 0;
    repeat
      if I < Len then A := P[I] else A := ' ';
      B := Names[Middle + I];
      Inc(I);
    until (A <> B) or (I > Len);
    if A = B then Exit(Ord(Names[Middle + I]) - Ord('0'));
    if A < B then High := Middle
    else
    begin
      { behind its semicolon the next one begins }
      Low := Middle + I - 1;
      while Names[Low] <> ';' do Inc(Low);
      Inc(Low);
    end;
  end;
  Result := -1;
end;

{ The longest ending of Host that is in the list and counts; the kind of its rule,
  or -1. }
function LookupSuffix(P: PAnsiChar; Len: SizeInt; Filter: TPrivateRegistryFilter; out SuffixLength: SizeInt): LongInt;
var Start: SizeInt;
begin
  SuffixLength := 0;
  Start := 0;
  while Start < Len do
  begin
    Result := LookupRule(P + Start, Len - Start);
    if (Result >= 0) and ((Result and kPrivateRule = 0) or (Filter = INCLUDE_PRIVATE_REGISTRIES)) then
    begin
      SuffixLength := Len - Start;
      Exit;
    end;
    { from the next dot on }
    while (Start < Len) and (P[Start] <> '.') do Inc(Start);
    Inc(Start);
  end;
  Result := -1;
end;

{ Host has no dots in front, and none at the end. }
function GetRegistryLengthInTrimmedHost(P: PAnsiChar; Len: SizeInt; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): TRegistryLength;
var
  Rule: LongInt;
  Length, I: SizeInt;
begin
  Result.Length := 0;
  Result.IsRegistryIdentifier := False;
  Rule := LookupSuffix(P, Len, Filter, Length);

  if Rule < 0 then
  begin
    { nothing is known: the last part, if there is something before it }
    if Unknown = INCLUDE_UNKNOWN_REGISTRIES then
    begin
      I := Len - 1;
      while (I >= 0) and (P[I] <> '.') do Dec(I);
      if I >= 0 then Result.Length := Len - I - 1;
    end;
    Exit;
  end;

  { An exception wins over a wildcard when the names are the same, but the wildcard
    does when there is more in front. }
  if Rule and kWildcardRule <> 0 then
  begin
    { for *.ck, ck is a registry, and so is a.ck; b.a.ck is not }
    I := Len - Length - 2;
    while (I >= 0) and (P[I] <> '.') do Dec(I);
    if (Length = Len) or (I < 0) then Result.IsRegistryIdentifier := True
    else Result.Length := Len - I - 1;
    Exit;
  end;

  if Rule and kExceptionRule <> 0 then
  begin
    { for !www.ck the registry is ck }
    I := Len - Length;
    while P[I] <> '.' do Inc(I);
    Result.Length := Len - I - 1;
    Exit;
  end;

  if Length = Len then Result.IsRegistryIdentifier := True
  else Result.Length := Length;
end;

function GetRegistryLengthImpl(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): TRegistryLength;
var First, Last: SizeInt;
begin
  Result.Length := kNoRegistryLength;
  Result.IsRegistryIdentifier := False;
  if Host = '' then Exit;

  First := 1;
  while (First <= System.Length(Host)) and (Host[First] = '.') do Inc(First);
  { nothing but dots }
  if First > System.Length(Host) then
  begin
    Result.Length := 0;
    Exit;
  end;
  { one dot at the end does not matter, but it is counted }
  Last := System.Length(Host);
  if Host[Last] = '.' then Dec(Last);

  Result := GetRegistryLengthInTrimmedHost(@Host[First], Last - First + 1, Unknown, Filter);
  if Result.Length <> 0 then Inc(Result.Length, System.Length(Host) - Last);
end;

{ The domain and registry of a host that is canonical and not a number. }
function GetDomainAndRegistryImpl(const Host: RawByteString; Filter: TPrivateRegistryFilter): RawByteString;
var
  Registry: TRegistryLength;
  I: SizeInt;
begin
  Result := '';
  if Host = '' then Exit;
  Registry := GetRegistryLengthImpl(Host, INCLUDE_UNKNOWN_REGISTRIES, Filter);
  if (Registry.Length = 0) or (Registry.Length = kNoRegistryLength) then Exit;
  { over the dot in front of the registry, and back to the one before that }
  I := System.Length(Host) - Registry.Length - 1;
  while (I > 0) and (Host[I] <> '.') do Dec(I);
  Result := System.Copy(Host, I + 1, MaxInt);
end;

{ the same, for one that may be a number }
function DomainOf(const Host: RawByteString; Filter: TPrivateRegistryFilter): RawByteString;
begin
  if (Host = '') or HostIsIPAddress(SV(Host)) then Exit('');
  Result := GetDomainAndRegistryImpl(Host, Filter);
end;

function GetDomainAndRegistry(const Host: RawByteString; Filter: TPrivateRegistryFilter): RawByteString;
var
  Info: TCanonHostInfo;
  Canon: RawByteString;
begin
  Canon := CanonicalizeHost(Host, Info);
  if (Canon = '') or Info.IsIPAddress then Exit('');
  Result := GetDomainAndRegistryImpl(Canon, Filter);
end;

function GetDomainAndRegistry(const Url: TGURL; Filter: TPrivateRegistryFilter): RawByteString;
begin
  Result := DomainOf(Url.Host, Filter);
end;

function GetDomainAndRegistry(const Origin: TOrigin; Filter: TPrivateRegistryFilter): RawByteString;
begin
  Result := DomainOf(Origin.Host, Filter);
end;

function SameDomainOrHost(const Host1, Host2: RawByteString; Filter: TPrivateRegistryFilter): Boolean;
var Domain: RawByteString;
begin
  if (Host1 = '') or (Host2 = '') then Exit(False);
  if Host1 = Host2 then Exit(True);
  Domain := DomainOf(Host1, Filter);
  Result := (Domain <> '') and (Domain = DomainOf(Host2, Filter));
end;

function SameDomainOrHost(const Url1, Url2: TGURL; Filter: TPrivateRegistryFilter): Boolean;
begin
  Result := SameDomainOrHost(Url1.Host, Url2.Host, Filter);
end;

function SameDomainOrHost(const Origin1, Origin2: TOrigin; Filter: TPrivateRegistryFilter): Boolean;
begin
  Result := SameDomainOrHost(Origin1.Host, Origin2.Host, Filter);
end;

function GetRegistryLength(const Url: TGURL; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt;
begin
  Result := GetRegistryLengthImpl(Url.Host, Unknown, Filter).Length;
end;

function GetCanonicalHostRegistryLength(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt;
begin
  Result := GetRegistryLengthImpl(Host, Unknown, Filter).Length;
end;

function PermissiveGetHostRegistryLength(const Host: UnicodeString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt;
var
  Components: array of TMappedHostComponent;
  Canon, Attempt: TCanonOutput;
  CanonHost, Registry: RawByteString;
  Current, Start, RegistryBegin: SizeInt;
  I: LongInt;
begin
  Components := nil;
  { Every part is made canonical by itself, and where it comes to is noted. }
  Current := 1;
  while Current <= System.Length(Host) do
  begin
    Start := Current;
    while (Current <= System.Length(Host)) and (Host[Current] <> '.') do Inc(Current);
    SetLength(Components, System.Length(Components) + 1);
    with Components[High(Components)] do
    begin
      { counted from 0 }
      OriginalBegin := Start - 1;
      OriginalEnd := Current - 1;
      CanonicalBegin := Canon.Length;
      IsCanonical := CanonicalizeHostSubstring(SV(PWideChar(Host) + Start - 1, Current - Start), Canon);
      { what cannot be made canonical is taken as it is, behind what was made of it }
      if not IsCanonical then Canon.Append(SV(UTF16ToUTF8(System.Copy(Host, Start, Current - Start))));
      CanonicalEnd := Canon.Length;
    end;
    if Current <= System.Length(Host) then Canon.Append(SV(RawByteString('.')));
    Inc(Current);
  end;

  CanonHost := Canon.ToString;
  Result := GetRegistryLengthImpl(CanonHost, Unknown, Filter).Length;
  if (Result = 0) or (Result = kNoRegistryLength) then Exit;
  RegistryBegin := System.Length(CanonHost) - Result;

  for I := 0 to High(Components) do
    with Components[I] do
    begin
      { nearly always the registry begins where one of the parts does }
      if RegistryBegin = CanonicalBegin then Exit(System.Length(Host) - OriginalBegin);
      if (RegistryBegin >= CanonicalEnd) or not IsCanonical then Continue;

      { Or else within one, which must have had a dot in disguise, such as %2E. Longer
        and longer ends of the part are made canonical, until the registry comes out. }
      Registry := System.Copy(CanonHost, RegistryBegin + 1, Result);
      Start := OriginalEnd;
      while Start > OriginalBegin do
      begin
        Dec(Start);
        Attempt.SetLength(0);
        if CanonicalizeHostSubstring(SV(PWideChar(Host) + Start, OriginalEnd - Start), Attempt) and
          (Attempt.ToString = Registry) then
          Exit(System.Length(Host) - Start);
      end;
    end;
  { only for names that are not right anyway }
  Result := 0;
end;

function PermissiveGetHostRegistryLength(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): SizeInt;
var
  Wide: UnicodeString;
begin
  { counted in UTF-16, and then in bytes again }
  Wide := UTF8ToUTF16(Host);
  Result := PermissiveGetHostRegistryLength(Wide, Unknown, Filter);
  if (Result <> 0) and (Result <> kNoRegistryLength) then
    Result := System.Length(UTF16ToUTF8(System.Copy(Wide, System.Length(Wide) - Result + 1, Result)));
end;

function HostHasRegistryControlledDomain(const Host: RawByteString; Unknown: TUnknownRegistryFilter;
  Filter: TPrivateRegistryFilter): Boolean;
var
  Info: TCanonHostInfo;
  Canon: RawByteString;
  Length: SizeInt;
begin
  Canon := CanonicalizeHost(Host, Info);
  case Info.Family of
    TFamily.IPV4, TFamily.IPV6: Exit(False);
    { not a right name, but its end may be one }
    TFamily.BROKEN: Length := PermissiveGetHostRegistryLength(Host, Unknown, Filter);
  else
    Length := GetRegistryLengthImpl(Canon, Unknown, Filter).Length;
  end;
  Result := (Length <> 0) and (Length <> kNoRegistryLength);
end;

function HostIsRegistryIdentifier(const CanonHost: RawByteString; Filter: TPrivateRegistryFilter): Boolean;
begin
  Result := GetRegistryLengthImpl(CanonHost, EXCLUDE_UNKNOWN_REGISTRIES, Filter).IsRegistryIdentifier;
end;

end.
