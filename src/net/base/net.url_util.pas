{ net.url_util - what the network wants to know of addresses and hosts.
  Ported from parts of net/base/url_util.h and .cc, Chromium 150.0.7871.323.
  Copyright 2013 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: only what the port has a use for so far is there. }
unit net.url_util;

{$mode delphi}{$H+}

interface

uses url.gurl, url.url_canon;

{ The canonical form of a host as it stands in an address, with brackets around
  IPv6; empty if it cannot be one. }
function CanonicalizeHost(const Host: RawByteString; out Info: TCanonHostInfo): RawByteString;
{ the same, but IPv6 may come without brackets }
function CanonicalizeHostSupportsBareIPV6(const Host: RawByteString; out Info: TCanonHostInfo): RawByteString;
{ Whether names of hosts may be written like that: letters, digits, - and _, parts of
  at most 63 characters, and the last part beginning with a letter or a digit. }
function IsCanonicalizedHostCompliant(const Host: RawByteString): Boolean;
{ localhost and what is under it, which is always this computer }
function HostStringIsLocalhost(const Host: RawByteString): Boolean;
function IsLocalhost(const Url: TGURL): Boolean;
{ 'www.google.com' and 443 to 'www.google.com:443' }
function GetHostAndPort(const Url: TGURL): RawByteString;
{ the same without the port, if it is the scheme's own }
function GetHostAndOptionalPort(const Url: TGURL): RawByteString;
{ without the name and password, and without the part behind #: what a server may see }
function SimplifyUrlForRequest(const Url: TGURL): TGURL;

implementation

uses
  base.strings.string_view, base.strings.string_number_conversions, url.url_parse, url.url_util, net.ip_address;

function CanonicalizeHost(const Host: RawByteString; out Info: TCanonHostInfo): RawByteString;
var
  Output: TCanonOutput;
  All: TComponent;
begin
  All := MakeRange(0, System.Length(Host));
  Info.Reset;
  CanonicalizeSpecialHostVerbose(SV(Host), All, Output, Info);
  if (Info.OutHost.Len > 0) and (Info.Family <> TFamily.BROKEN) then Result := Output.ToString
  else Result := '';
end;

function CanonicalizeHostSupportsBareIPV6(const Host: RawByteString; out Info: TCanonHostInfo): RawByteString;
begin
  if System.Pos(RawByteString(':'), Host) > 0 then Result := CanonicalizeHost('[' + Host + ']', Info)
  else Result := CanonicalizeHost(Host, Info);
end;

function IsCanonicalizedHostCompliant(const Host: RawByteString): Boolean;
var
  InComponent, StartedAlphanumeric: Boolean;
  LabelSize, I: SizeInt;
  C: AnsiChar;
begin
  { 253 characters, and a dot at the end }
  if (Host = '') or (System.Length(Host) > 254) or
    ((System.Length(Host) = 254) and (Host[254] <> '.')) then Exit(False);
  InComponent := False;
  StartedAlphanumeric := False;
  LabelSize := 0;
  for I := 1 to System.Length(Host) do
  begin
    C := Host[I];
    Inc(LabelSize);
    if not InComponent then
    begin
      StartedAlphanumeric := C in ['a'..'z', 'A'..'Z', '0'..'9'];
      if not StartedAlphanumeric and not (C in ['-', '_']) then Exit(False);
      InComponent := True;
    end
    else if C = '.' then
    begin
      InComponent := False;
      { 63 characters and this dot }
      if (LabelSize > 64) or (LabelSize = 1) then Exit(False);
      LabelSize := 0;
    end
    else if not (C in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then Exit(False);
  end;
  if LabelSize > 63 then Exit(False);
  Result := StartedAlphanumeric;
end;

function HostStringIsLocalhost(const Host: RawByteString): Boolean;
var
  Address: TIPAddress;
  Name: RawByteString;
begin
  if ParseIPLiteral(Host, Address) then Exit(IsLoopback(Address));
  Name := LowerCase(Host);
  if (Name <> '') and (Name[System.Length(Name)] = '.') then System.Delete(Name, System.Length(Name), 1);
  Result := (Name = 'localhost') or
    ((System.Length(Name) > 10) and (System.Copy(Name, System.Length(Name) - 9, 10) = '.localhost'));
end;

function IsLocalhost(const Url: TGURL): Boolean;
begin
  Result := HostStringIsLocalhost(Url.HostNoBrackets);
end;

function GetHostAndPort(const Url: TGURL): RawByteString;
begin
  Result := Url.Host + ':' + NumberToString(Url.EffectiveIntPort);
end;

function GetHostAndOptionalPort(const Url: TGURL): RawByteString;
begin
  Result := Url.Host;
  if Url.HasPort then Result := Result + ':' + Url.Port;
end;

function SimplifyUrlForRequest(const Url: TGURL): TGURL;
var Replacements: TReplacements;
begin
  if not Url.HasUsername and not Url.HasPassword and not Url.HasRef then Exit(Url);
  Replacements.ClearUsername;
  Replacements.ClearPassword;
  Replacements.ClearRef;
  Result := Url.ReplaceComponents(Replacements);
end;

end.
