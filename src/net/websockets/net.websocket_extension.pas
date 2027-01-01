{ net.websocket_extension - the header Sec-WebSocket-Extensions,
  and the only extension that there is: permessage-deflate,
  RFC 7692, which compresses messages. After net/websockets of Chromium 150.0.7871.323: websocket_extension.*,
  websocket_extension_parser.* and websocket_deflate_parameters.*. Copyright 2013-2025 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit net.websocket_extension;

{$mode delphi}{$H+}

interface

uses
  net.http_util;

type
  { "name; one=1; two". A parameter without a value has '' }
  TWebSocketExtension = record
    Name: RawByteString;
    Parameters: TNameValues;
  end;
  TWebSocketExtensions = array of TWebSocketExtension;

  { What the two sides have agreed upon }
  TWebSocketDeflateParameters = record
    { Every message is compressed by itself. Otherwise a message can refer to those before it }
    ServerNoContextTakeOver, ClientNoContextTakeOver: Boolean;
    { How far back it may refer, as a power of two from 8 to 15. 0 if nothing was said }
    ServerMaxWindowBits, ClientMaxWindowBits: LongInt;
    { client_max_window_bits was there, maybe without a value, which is not allowed in an answer }
    HasClientMaxWindowBits: Boolean;
    { False if it makes no sense, and Error says why }
    function Initialize(const Extension: TWebSocketExtension; out Error: RawByteString): Boolean;
    function IsValidAsResponse(out Error: RawByteString): Boolean;
  end;

const
  { what this browser offers to every server }
  kWebSocketExtensionsOffer = 'permessage-deflate; client_max_window_bits';

{ all that is in one header, separated by commas. nil if anything in it is wrong }
function ParseWebSocketExtensions(const Data: RawByteString): TWebSocketExtensions;

implementation

uses
  SysUtils;

{ --- the header --- }

function ParseWebSocketExtensions(const Data: RawByteString): TWebSocketExtensions;
var
  Place: SizeInt;

  procedure SkipSpaces;
  begin
    while (Place <= Length(Data)) and (Data[Place] in [' ', #9]) do
      Inc(Place);
  end;

  { Is this the next character? Then it is passed. }
  function Take(C: AnsiChar): Boolean;
  begin
    SkipSpaces;
    Result := (Place <= Length(Data)) and (Data[Place] = C);
    if Result then
      Inc(Place);
  end;

  function TakeToken(out Token: RawByteString): Boolean;
  var
    First: SizeInt;
  begin
    SkipSpaces;
    First := Place;
    while (Place <= Length(Data)) and IsTokenChar(Data[Place]) do
      Inc(Place);
    Token := Copy(Data, First, Place - First);
    Result := Token <> '';
  end;

  { After the first quotation mark. Also in quotation marks only the characters of tokens are allowed. }
  function TakeRestOfQuoted(out Token: RawByteString): Boolean;
  begin
    Token := '';
    while (Place <= Length(Data)) and (Data[Place] <> '"') do
    begin
      if Data[Place] = '\' then
        Inc(Place);
      if (Place > Length(Data)) or not IsTokenChar(Data[Place]) then
        Exit(False);
      Token := Token + Data[Place];
      Inc(Place);
    end;
    Result := Take('"') and (Token <> '');
  end;

  function TakeExtension(out Extension: TWebSocketExtension): Boolean;
  var
    P: TNameValue;
  begin
    Extension.Parameters := nil;
    if not TakeToken(Extension.Name) then
      Exit(False);
    while Take(';') do
    begin
      if not TakeToken(P.Name) then
        Exit(False);
      P.Value := '';
      if Take('=') then
        if Take('"') then
        begin
          if not TakeRestOfQuoted(P.Value) then
            Exit(False);
        end
        else if not TakeToken(P.Value) then
          Exit(False);
      Insert(P, Extension.Parameters, MaxInt);
    end;
    Result := True;
  end;

var
  Extension: TWebSocketExtension;
begin
  Result := nil;
  Place := 1;
  repeat
    if not TakeExtension(Extension) then
      Exit(nil);
    Insert(Extension, Result, MaxInt);
  until not Take(',');
  SkipSpaces;
  if Place <= Length(Data) then
    Result := nil;
end;

{ --- TWebSocketDeflateParameters --- }

{ A number from 8 to 15, with digits only and without a zero in front. }
function GetWindowBits(const Value: RawByteString; out Bits: LongInt): Boolean;
var
  C: AnsiChar;
begin
  for C in Value do
    if not (C in ['0'..'9']) then
      Exit(False);
  Result := (Value <> '') and (Value[1] <> '0') and TryStrToInt(Value, Bits) and (Bits >= 8) and (Bits <= 15);
end;

function TWebSocketDeflateParameters.Initialize(const Extension: TWebSocketExtension;
  out Error: RawByteString): Boolean;

  function Duplicate(const Name: RawByteString): Boolean;
  begin
    Error := 'Received duplicate permessage-deflate extension parameter ' + Name;
    Result := False;
  end;

  function Invalid(const Name: RawByteString): Boolean;
  begin
    Error := 'Received invalid ' + Name + ' parameter';
    Result := False;
  end;

  { One that has no value and may come only once. }
  function Switch(const P: TNameValue; var Flag: Boolean): Boolean;
  begin
    if Flag then
      Exit(Duplicate(P.Name));
    if P.Value <> '' then
      Exit(Invalid(P.Name));
    Flag := True;
    Result := True;
  end;

var
  P: TNameValue;
begin
  Self := Default(TWebSocketDeflateParameters);
  Error := '';
  if Extension.Name <> 'permessage-deflate' then
  begin
    Error := 'extension name doesn''t match';
    Exit(False);
  end;
  for P in Extension.Parameters do
    if P.Name = 'server_no_context_takeover' then
    begin
      if not Switch(P, ServerNoContextTakeOver) then
        Exit(False);
    end
    else if P.Name = 'client_no_context_takeover' then
    begin
      if not Switch(P, ClientNoContextTakeOver) then
        Exit(False);
    end
    else if P.Name = 'server_max_window_bits' then
    begin
      if ServerMaxWindowBits <> 0 then
        Exit(Duplicate(P.Name));
      if not GetWindowBits(P.Value, ServerMaxWindowBits) then
        Exit(Invalid(P.Name));
    end
    else if P.Name = 'client_max_window_bits' then
    begin
      if HasClientMaxWindowBits then
        Exit(Duplicate(P.Name));
      HasClientMaxWindowBits := True;
      if (P.Value <> '') and not GetWindowBits(P.Value, ClientMaxWindowBits) then
        Exit(Invalid(P.Name));
    end
    else
    begin
      Error := 'Received an unexpected permessage-deflate extension parameter';
      Exit(False);
    end;
  Result := True;
end;

function TWebSocketDeflateParameters.IsValidAsResponse(out Error: RawByteString): Boolean;
begin
  Error := '';
  Result := not HasClientMaxWindowBits or (ClientMaxWindowBits <> 0);
  if not Result then
    Error := 'client_max_window_bits must have value';
end;

end.
