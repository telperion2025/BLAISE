{ net.ip_address - the numbers of computers in the network.
  Ported from net/base/ip_address.h and .cc, Chromium 150.0.7871.323. Copyright
  2015 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here: an address is simply a string of its 4 or 16 bytes, in
  the order they are sent. Certificates have them like that as well. }
unit net.ip_address;

{$mode delphi}{$H+}

interface

type
  { 4 bytes for IPv4 and 16 for IPv6; empty is none }
  TIPAddress = RawByteString;
  TIPAddressList = array of TIPAddress;

function IPAddress(A, B, C, D: Byte): TIPAddress;
{ 127.0.0.1 or ::1, without brackets, and only in full: 127.1 is not accepted }
function ParseIPLiteral(const Literal: RawByteString; out Address: TIPAddress): Boolean;
{ 127.0.0.1 or ::1, without brackets }
function IPAddressToString(const Address: TIPAddress): RawByteString;
{ 127.0.0.1:80 or [::1]:80 }
function IPAddressToStringWithPort(const Address: TIPAddress; Port: Word): RawByteString;

{ whether the first Bits bits are the same }
function IPAddressMatchesPrefix(const Address, Prefix: TIPAddress; Bits: LongInt): Boolean;
{ whether it is for the whole world, and not for one house or company }
function IsPubliclyRoutable(const Address: TIPAddress): Boolean;
{ the computer itself }
function IsLoopback(const Address: TIPAddress): Boolean;
{ 0.0.0.0 or :: }
function IsZero(const Address: TIPAddress): Boolean;
{ ::ffff:1.2.3.4 is 1.2.3.4 in the clothes of IPv6 }
function IsIPv4MappedIPv6(const Address: TIPAddress): Boolean;
function ConvertIPv4ToIPv4MappedIPv6(const Address: TIPAddress): TIPAddress;
function ConvertIPv4MappedIPv6ToIPv4(const Address: TIPAddress): TIPAddress;

implementation

uses base.strings.string_view, base.strings.string_number_conversions, url.url_parse, url.url_canon;

const
  kIPv4MappedPrefix: TIPAddress = #0#0#0#0#0#0#0#0#0#0#$FF#$FF;

function IPAddress(A, B, C, D: Byte): TIPAddress;
begin
  SetLength(Result, 4);
  Result[1] := AnsiChar(A);
  Result[2] := AnsiChar(B);
  Result[3] := AnsiChar(C);
  Result[4] := AnsiChar(D);
end;

function ParseIPLiteral(const Literal: RawByteString; out Address: TIPAddress): Boolean;
var
  Info: TCanonHostInfo;
  Output: TCanonOutput;
  Text: RawByteString;
begin
  { the code for addresses of pages knows how to read both kinds; IPv6 it wants in
    brackets }
  Text := Literal;
  if System.Pos(RawByteString(':'), Text) > 0 then Text := '[' + Text + ']';
  CanonicalizeIPAddress(SV(Text), Output, Info);
  Result := Info.IsIPAddress;
  { in the address of a page 127.1 is 127.0.0.1, but not here }
  if (Info.Family = TFamily.IPV4) and (Info.NumIpv4Components <> 4) then Result := False;
  if Result then SetString(Address, PAnsiChar(@Info.Address[0]), Info.AddressLength);
end;

function IPAddressToString(const Address: TIPAddress): RawByteString;
var
  Output: TCanonOutput;
begin
  case System.Length(Address) of
    4: Result := NumberToString(Ord(Address[1])) + '.' + NumberToString(Ord(Address[2])) + '.' +
         NumberToString(Ord(Address[3])) + '.' + NumberToString(Ord(Address[4]));
    16:
    begin
      AppendIPv6Address(@Address[1], Output);
      Result := Output.ToString;
    end;
  else
    Result := '';
  end;
end;

function IPAddressToStringWithPort(const Address: TIPAddress; Port: Word): RawByteString;
begin
  Result := IPAddressToString(Address);
  if System.Length(Address) = 16 then Result := '[' + Result + ']';
  if Result <> '' then Result := Result + ':' + NumberToString(Port);
end;

function IPAddressMatchesPrefix(const Address, Prefix: TIPAddress; Bits: LongInt): Boolean;
var
  I: SizeInt;
  Mask: Byte;
begin
  { one is IPv4 and the other IPv6: compared as IPv6 both, where the prefix of an
    IPv4 address is 96 bits longer }
  if (System.Length(Address) = 4) and (System.Length(Prefix) = 16) then
    Exit(IPAddressMatchesPrefix(ConvertIPv4ToIPv4MappedIPv6(Address), Prefix, Bits));
  if (System.Length(Address) = 16) and (System.Length(Prefix) = 4) then
    Exit(IPAddressMatchesPrefix(Address, ConvertIPv4ToIPv4MappedIPv6(Prefix), Bits + 96));
  for I := 1 to Bits div 8 do
    if Address[I] <> Prefix[I] then Exit(False);
  Mask := Byte($FF00 shr (Bits and 7));
  Result := (Mask = 0) or ((Ord(Address[Bits div 8 + 1]) xor Ord(Prefix[Bits div 8 + 1])) and Mask = 0);
end;

function IsPubliclyRoutable(const Address: TIPAddress): Boolean;
type
  TRange = record
    First: array[0..3] of Byte;
    Bits: LongInt;
  end;
const
  { what is kept for other uses: own networks, examples in books, groups }
  kReservedIPv4Ranges: array[0..13] of TRange = (
    (First: (0, 0, 0, 0); Bits: 8), (First: (10, 0, 0, 0); Bits: 8), (First: (100, 64, 0, 0); Bits: 10),
    (First: (127, 0, 0, 0); Bits: 8), (First: (169, 254, 0, 0); Bits: 16), (First: (172, 16, 0, 0); Bits: 12),
    (First: (192, 0, 0, 0); Bits: 24), (First: (192, 0, 2, 0); Bits: 24), (First: (192, 88, 99, 0); Bits: 24),
    (First: (192, 168, 0, 0); Bits: 16), (First: (198, 18, 0, 0); Bits: 15), (First: (198, 51, 100, 0); Bits: 24),
    (First: (203, 0, 113, 0); Bits: 24), (First: (224, 0, 0, 0); Bits: 3));
var
  I: LongInt;
begin
  case System.Length(Address) of
    4:
    begin
      for I := 0 to High(kReservedIPv4Ranges) do
        with kReservedIPv4Ranges[I] do
          if IPAddressMatchesPrefix(Address, IPAddress(First[0], First[1], First[2], First[3]), Bits) then
            Exit(False);
      Result := True;
    end;
    { of IPv6 only 2000::/3, and the groups in ff00::/8 }
    16: Result := (Ord(Address[1]) and $E0 = $20) or (Address[1] = #$FF) or
      (IsIPv4MappedIPv6(Address) and IsPubliclyRoutable(ConvertIPv4MappedIPv6ToIPv4(Address)));
  else
    Result := True;
  end;
end;

function IsLoopback(const Address: TIPAddress): Boolean;
begin
  if IsIPv4MappedIPv6(Address) then Exit(Address[13] = #127);
  if System.Length(Address) = 4 then Exit(Address[1] = #127);
  Result := Address = #0#0#0#0#0#0#0#0#0#0#0#0#0#0#0#1;
end;

function IsZero(const Address: TIPAddress): Boolean;
var I: SizeInt;
begin
  for I := 1 to System.Length(Address) do
    if Address[I] <> #0 then Exit(False);
  Result := Address <> '';
end;

function IsIPv4MappedIPv6(const Address: TIPAddress): Boolean;
begin
  Result := (System.Length(Address) = 16) and (System.Copy(Address, 1, 12) = kIPv4MappedPrefix);
end;

function ConvertIPv4ToIPv4MappedIPv6(const Address: TIPAddress): TIPAddress;
begin
  Result := kIPv4MappedPrefix + Address;
end;

function ConvertIPv4MappedIPv6ToIPv4(const Address: TIPAddress): TIPAddress;
begin
  Result := System.Copy(Address, 13, 4);
end;

end.
