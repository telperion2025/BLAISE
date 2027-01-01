{ net.transport_security_state - hosts that have said that they want to be asked over TLS
  only (HSTS, RFC 6797).
  Ported from the dynamic part of net/http/transport_security_state.cc and from
  net/http/http_security_headers.cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A host says so with the header Strict-Transport-Security, and for how long. From then on
  a link that begins with http: is changed before anything is sent, so that nobody on the
  way can answer in place of the host.

  What is different here: Chromium also comes with a list of hosts for which this is so
  from the beginning. It is not here, so the first question may still go out over HTTP. }
unit net.transport_security_state;

{$mode delphi}{$H+}

interface

uses
  base.time.time;

type
  TTransportSecurityState = class
  private
    FHosts: array of record
      Host: RawByteString;
      Expires: TTime;
      { and for all names that end with it }
      IncludeSubdomains: Boolean;
    end;
    function Find(const Host: RawByteString): SizeInt;
  public
    { what a host has said over TLS. False if it makes no sense }
    function AddHSTSHeader(const Host, Value: RawByteString): Boolean;
    function ShouldUpgradeToSSL(const Host: RawByteString): Boolean;
  end;

{ 'max-age=31536000; includeSubDomains'. False without a max-age, or if anything is there twice }
function ParseHSTSHeader(const Value: RawByteString; out MaxAge: TTimeDelta; out IncludeSubdomains: Boolean): Boolean;

implementation

uses
  net.http_util, net.ip_address;

const
  { ten years: nobody needs to say more }
  kMaxHSTSAgeSecs = 86400 * 365 * 10;

function ParseHSTSHeader(const Value: RawByteString; out MaxAge: TTimeDelta; out IncludeSubdomains: Boolean): Boolean;
var
  Part, Name, Text: RawByteString;
  I, At, Digits: SizeInt;
  Seconds_: Int64;
  HasMaxAge, IsQuoted: Boolean;
begin
  Result := False;
  IncludeSubdomains := False;
  HasMaxAge := False;
  Seconds_ := 0;
  for Part in SplitValues(Value, ';') do
  begin
    if Part = '' then
      Continue;
    At := Pos('=', Part);
    if At = 0 then
      At := Length(Part) + 1;
    Name := TrimLWS(Copy(Part, 1, At - 1));
    Text := TrimLWS(Copy(Part, At + 1, MaxInt));
    if not IsToken(Name) then
      Exit;
    if EqualsNoCase(Name, 'max-age') then
    begin
      if HasMaxAge then
        Exit;
      HasMaxAge := True;
      IsQuoted := (Length(Text) >= 2) and (Text[1] = '"') and (Text[Length(Text)] = '"');
      if IsQuoted then
        Text := Copy(Text, 2, Length(Text) - 2);
      Digits := Length(Text);
      if Digits = 0 then
        Exit;
      for I := 1 to Digits do
      begin
        if not (Text[I] in ['0'..'9']) then
          Exit;
        if Seconds_ < kMaxHSTSAgeSecs then
          Seconds_ := Seconds_ * 10 + Ord(Text[I]) - Ord('0');
      end;
      if Seconds_ > kMaxHSTSAgeSecs then
        Seconds_ := kMaxHSTSAgeSecs;
    end
    else if EqualsNoCase(Name, 'includesubdomains') then
    begin
      if IncludeSubdomains or (At <= Length(Part)) then
        Exit;
      IncludeSubdomains := True;
    end;
  end;
  MaxAge := Seconds(Seconds_);
  Result := HasMaxAge;
end;

function TTransportSecurityState.Find(const Host: RawByteString): SizeInt;
begin
  for Result := 0 to High(FHosts) do
    if FHosts[Result].Host = Host then
      Exit;
  Result := -1;
end;

function TTransportSecurityState.AddHSTSHeader(const Host, Value: RawByteString): Boolean;
var
  MaxAge: TTimeDelta;
  IncludeSubdomains: Boolean;
  I: SizeInt;
  Address: TIPAddress;
begin
  if ParseIPLiteral(Host, Address) or not ParseHSTSHeader(Value, MaxAge, IncludeSubdomains) then
    Exit(False);
  Result := True;
  I := Find(Host);
  if MaxAge.InSeconds = 0 then
  begin
    { it has changed its mind }
    if I >= 0 then
      System.Delete(FHosts, I, 1);
    Exit;
  end;
  if I < 0 then
  begin
    I := Length(FHosts);
    SetLength(FHosts, I + 1);
  end;
  FHosts[I].Host := Host;
  FHosts[I].Expires := TTime.Now + MaxAge;
  FHosts[I].IncludeSubdomains := IncludeSubdomains;
end;

function TTransportSecurityState.ShouldUpgradeToSSL(const Host: RawByteString): Boolean;
var
  Name: RawByteString;
  I, Dot: SizeInt;
  IsItself: Boolean;
begin
  Name := Host;
  if (Name <> '') and (Name[Length(Name)] = '.') then
    SetLength(Name, Length(Name) - 1);
  IsItself := True;
  { www.example.com, then example.com, then com }
  repeat
    I := Find(Name);
    if (I >= 0) and (FHosts[I].Expires > TTime.Now) and (IsItself or FHosts[I].IncludeSubdomains) then
      Exit(True);
    IsItself := False;
    Dot := Pos('.', Name);
    System.Delete(Name, 1, Dot);
  until Dot = 0;
  Result := False;
end;

end.
