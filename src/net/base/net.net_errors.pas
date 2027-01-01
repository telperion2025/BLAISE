{ net.net_errors - what can go wrong in the network, as numbers.
  Ported from net/base/net_errors.h and .cc and net_error_list.h, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Zero is good, and all errors are negative. The hundreds say what they are of:
  100 is connections, 200 certificates, 300 HTTP, 400 the cache, 800 names of
  hosts. The list itself is made by tools/net.py. }
unit net.net_errors;

{$mode delphi}{$H+}

interface

type
  TErrorName = record
    Value: LongInt;
    Name: PAnsiChar;
  end;

{$I net.net_error_list.inc}

{ net::ERR_FAILED, as pages about errors and the console show it }
function ErrorToString(Error: LongInt): RawByteString;
{ the same without net:: in front }
function ErrorToShortString(Error: LongInt): RawByteString;
{ errors of certificates, which a user may decide to overlook }
function IsCertificateError(Error: LongInt): Boolean;

implementation

function ErrorToShortString(Error: LongInt): RawByteString;
var I: SizeInt;
begin
  if Error = OK then Exit('OK');
  for I := 0 to High(kErrors) do
    if kErrors[I].Value = Error then Exit(kErrors[I].Name);
  Result := '<unknown>';
end;

function ErrorToString(Error: LongInt): RawByteString;
begin
  Result := 'net::' + ErrorToShortString(Error);
end;

function IsCertificateError(Error: LongInt): Boolean;
begin
  { certificates have the numbers from -200 downwards, up to ERR_CERT_END }
  Result := ((Error <= ERR_CERT_COMMON_NAME_INVALID) and (Error > ERR_CERT_END)) or
    (Error = ERR_SSL_PINNED_KEY_NOT_IN_CERT_CHAIN);
end;

end.
