{ url.url_canon - brings web addresses into the one form in which those that
  mean the same are the same. Ported from url/url_canon.h, url_canon_*.cc,
  url_canon_internal.h, url_canon_ip.h and url_features.cc, Chromium
  150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The parts keep the names of the original's files, and are here:
    url.url_canon.inc                    the interface
    url.url_canon_internal.inc           what the others share
    url.url_canon_etc.inc                scheme, user, port, ref
    url.url_canon_host.inc, _ip.inc      the host
    url.url_canon_path.inc, _query.inc   the path, the query
    url.url_canon_stdurl.inc, _non_special_url.inc, _fileurl.inc,
    _filesystemurl.inc, _pathurl.inc, _mailtourl.inc   whole addresses
    url.url_canon_relative.inc           relative ones
  Each is compiled twice, for 8 and for 16 bits a character.

  What is different here:
  - CanonOutputT and its descendants are one record with a buffer that grows.
    The original begins with one on the stack, to be faster.
  - StdStringCanonOutput is not there: ToString gives a string.
  - The types of characters are sets of Pascal's instead of tables of bits.
  - The features of url_features.cc are plain variables. }
unit url.url_canon;

{$mode delphi}{$H+}{$macro on}{$scopedenums on}

interface

uses base.strings.string_view, base.strings.utf_string_conversion_utils, url.url_parse;

type
  { the rules for host and path are not the same for these }
  TCanonMode = (kSpecialURL, kNonSpecialURL, kFileURL);

  { what there is behind a scheme }
  TSchemeType = (
    SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION,
    SCHEME_WITH_HOST_AND_PORT,
    SCHEME_WITH_HOST,
    SCHEME_WITHOUT_AUTHORITY);

  TFamily = (
    { no number, but a name }
    NEUTRAL,
    { looks like one, but is not right }
    BROKEN,
    IPV4,
    IPV6);

  TCanonHostInfo = record
    Family: TFamily;
    { how many numbers there were in the original: 192.168.1 has 3 }
    NumIpv4Components: LongInt;
    OutHost: TComponent;
    { 4 or 16 bytes, in the order of the net }
    Address: array[0..15] of Byte;
    procedure Reset;
    function IsIPAddress: Boolean;
    function AddressLength: LongInt;
  end;

  TCharSet = set of AnsiChar;

{$define INTERFACE_PART}
{$define TYPES}
{$define TView := TStringView}{$define CHAR := AnsiChar}{$define TText := RawByteString}
{$define TCanon := TCanonOutput}{$define TRepl := TReplacements}
{$I url.url_canon.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define TText := UnicodeString}
{$define TCanon := TCanonOutputW}{$define TRepl := TReplacementsW}
{$I url.url_canon.inc}
{$undef TYPES}

  { from UTF-16 to the character set of a page }
  TCharsetConverter = class
    procedure ConvertFromUtf16(const Input: TStringView16; var Output: TCanonOutput); virtual; abstract;
  end;

const
  { ---- url_canon_internal.h: who may stand where without being escaped ---- }
  CHAR_QUERY = ['!', '$'..'&', '('..';', '=', '?'..'~'];
  CHAR_USERINFO = ['!', '$'..'&', '('..'.', '0'..'9', 'A'..'Z', '_', 'a'..'z', '~'];
  { in a number, hexadecimal ones included }
  CHAR_IPV4 = ['.', '0'..'9', 'A'..'F', 'X', 'a'..'f', 'x'];
  { encodeURIComponent of JavaScript, but for the ' }
  CHAR_COMPONENT = ['!', '('..'*', '-', '.', '0'..'9', 'A'..'Z', '_', 'a'..'z', '~'];

  kUnicodeReplacementCharacter = $FFFD;

var
  { ---- url_features.cc ---- as they are in this version; tests change them }
  kDisallowSpaceCharacterInURLHostParsing: Boolean = False;
  kUseIDNAContextJRules: Boolean = True;
  kNonSpecialLeadingSlashHandling: Boolean = True;
  kPreservePercentEncodedDotInPath: Boolean = True;

{$define TView := TStringView}{$define CHAR := AnsiChar}{$define TText := RawByteString}
{$define TCanon := TCanonOutput}{$define TRepl := TReplacements}
{$I url.url_canon.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define TText := UnicodeString}
{$define TCanon := TCanonOutputW}{$define TRepl := TReplacementsW}
{$I url.url_canon.inc}
{$undef INTERFACE_PART}

{ the port that need not be written, or PORT_UNSPECIFIED }
function DefaultPortForScheme(const Scheme: TStringView): LongInt;

{ ---- url_canon_internal.h ---- }

{ small, or #0 if it may not stand in a scheme }
function CanonicalSchemeChar(Ch: WideChar): AnsiChar;
procedure AppendEscapedChar(Ch: Byte; var Output: TCanonOutput); overload;
procedure AppendEscapedChar(Ch: Byte; var Output: TCanonOutputW); overload;
procedure AppendUtf8Value(CharValue: UChar32; var Output: TCanonOutput);
procedure AppendUtf8EscapedValue(CharValue: UChar32; var Output: TCanonOutput);
procedure AppendUtf16Value(CodePoint: UChar32; var Output: TCanonOutputW);
{ False if anything was not right, which is then U+FFFD }
function ConvertUtf16ToUtf8(const Input: TStringView16; var Output: TCanonOutput): Boolean;
function ConvertUtf8ToUtf16(const Input: TStringView; var Output: TCanonOutputW): Boolean;
{ Puts the parts that Repl has into Overridden. In UTF-16 they go through
  Utf8Buffer, which must stay }
function SetupOverrideComponents(const Repl: TReplacements; var Utf8Buffer: TCanonOutput; var Overridden: TReplacements): Boolean; overload;
function SetupOverrideComponents(const Repl: TReplacementsW; var Utf8Buffer: TCanonOutput; var Overridden: TReplacements): Boolean; overload;

{ the digits that Str begins with, in any system up to 36. It does not see
  when there are too many }
function StringToUint64WithBase(const Str: TStringView; Base_: Byte): QWord;

{ ---- url_canon_ip.h ---- }

procedure AppendIPv4Address(Address: PByte; var Output: TCanonOutput);
procedure AppendIPv6Address(Address: PByte; var Output: TCanonOutput);

implementation

uses base.strings.string_util, base.strings.string_number_conversions, url.url_constants, url.url_idna, url.url_util;

{ ----------------------------------------------- url_canon_internal.cc --- }

procedure TCanonHostInfo.Reset;
begin
  { no address, until one is found }
  Family := TFamily.NEUTRAL;
  NumIpv4Components := 0;
  OutHost.Reset;
  FillChar(Address, SizeOf(Address), 0);
end;

function TCanonHostInfo.IsIPAddress: Boolean;
begin
  Result := (Family = TFamily.IPV4) or (Family = TFamily.IPV6);
end;

function TCanonHostInfo.AddressLength: LongInt;
begin
  case Family of
    TFamily.IPV4: Result := 4;
    TFamily.IPV6: Result := 16;
  else
    Result := 0;
  end;
end;

const
  HexDigits: array[0..15] of AnsiChar = '0123456789ABCDEF';

procedure AppendEscapedChar(Ch: Byte; var Output: TCanonOutput);
begin
  Output.PushBack('%');
  { the two halves of the byte, as large hexadecimal digits: that is the
    canonical form }
  Output.PushBack(HexDigits[Ch shr 4]);
  Output.PushBack(HexDigits[Ch and 15]);
end;

procedure AppendEscapedChar(Ch: Byte; var Output: TCanonOutputW);
begin
  Output.PushBack('%');
  Output.PushBack(WideChar(Ord(HexDigits[Ch shr 4])));
  Output.PushBack(WideChar(Ord(HexDigits[Ch and 15])));
end;

procedure AppendUtf8Value(CharValue: UChar32; var Output: TCanonOutput);
var B: array[0..3] of Byte; I: LongInt;
begin
  { one to four bytes }
  for I := 0 to Utf8Write(CharValue, @B) - 1 do Output.PushBack(AnsiChar(B[I]));
end;

procedure AppendUtf8EscapedValue(CharValue: UChar32; var Output: TCanonOutput);
var B: array[0..3] of Byte; I: LongInt;
begin
  { a character that is not ASCII becomes %XX for each byte of its UTF-8 }
  for I := 0 to Utf8Write(CharValue, @B) - 1 do AppendEscapedChar(B[I], Output);
end;

procedure AppendUtf16Value(CodePoint: UChar32; var Output: TCanonOutputW);
var W: array[0..1] of WideChar; I: LongInt;
begin
  { two units for what is beyond U+FFFF }
  for I := 0 to Utf16Write(CodePoint, @W) - 1 do Output.PushBack(W[I]);
end;

function StringToUint64WithBase(const Str: TStringView; Base_: Byte): QWord;
var I: SizeInt; Value: LongInt;
begin
  Result := 0;
  for I := 0 to Str.Len - 1 do
  begin
    case Str.Data[I] of
      '0'..'9': Value := Ord(Str.Data[I]) - Ord('0');
      'A'..'Z': Value := Ord(Str.Data[I]) - Ord('A') + 10;
      'a'..'z': Value := Ord(Str.Data[I]) - Ord('a') + 10;
    else
      Exit;
    end;
    { the first character that is no digit of this system ends the number }
    if Value >= Base_ then Exit;
    Result := Result * Base_ + LongWord(Value);
  end;
end;

{$define TView := TStringView}{$define CHAR := AnsiChar}{$define TText := RawByteString}
{$define TCanon := TCanonOutput}{$define TRepl := TReplacements}
{$I url.url_canon_internal.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define TText := UnicodeString}
{$define TCanon := TCanonOutputW}{$define TRepl := TReplacementsW}
{$I url.url_canon_internal.inc}

function ConvertUtf16ToUtf8(const Input: TStringView16; var Output: TCanonOutput): Boolean;
var I: SizeInt; C: UChar32;
begin
  Result := True;
  I := 0;
  while I < Input.Len do
  begin
    { goes on after an error, so that Output has all that can be shown }
    Result := ReadUtfCharLossy(Input, I, C) and Result;
    AppendUtf8Value(C, Output);
    Inc(I);
  end;
end;

function ConvertUtf8ToUtf16(const Input: TStringView; var Output: TCanonOutputW): Boolean;
var I: SizeInt; C: UChar32;
begin
  Result := True;
  { I stays at the last unit of the character, so one more goes to the next }
  I := 0;
  while I < Input.Len do
  begin
    Result := ReadUtfCharLossy(Input, I, C) and Result;
    AppendUtf16Value(C, Output);
    Inc(I);
  end;
end;

{ already UTF-8: the views can be used as they are, and the buffer stays empty }
function SetupOverrideComponents(const Repl: TReplacements; var Utf8Buffer: TCanonOutput; var Overridden: TReplacements): Boolean;
begin
  if Repl.IsSchemeOverridden then Overridden.SetScheme(Repl.Sources.Scheme, Repl.Components.Scheme);
  if Repl.IsUsernameOverridden then Overridden.SetUsername(Repl.Sources.Username, Repl.Components.Username);
  if Repl.IsPasswordOverridden then Overridden.SetPassword(Repl.Sources.Password, Repl.Components.Password);
  if Repl.IsHostOverridden then Overridden.SetHost(Repl.Sources.Host, Repl.Components.Host);
  if Repl.IsPortOverridden then Overridden.SetPort(Repl.Sources.Port, Repl.Components.Port);
  if Repl.IsPathOverridden then Overridden.SetPath(Repl.Sources.Path, Repl.Components.Path);
  if Repl.IsQueryOverridden then Overridden.SetQuery(Repl.Sources.Query, Repl.Components.Query);
  if Repl.IsRefOverridden then Overridden.SetRef(Repl.Sources.Ref, Repl.Components.Ref);
  Result := True;
end;

function SetupOverrideComponents(const Repl: TReplacementsW; var Utf8Buffer: TCanonOutput; var Overridden: TReplacements): Boolean;

  { writes one part behind the others in the buffer, and says where it is }
  function Prepare(IsOverridden: Boolean; const Source: TStringView16; var Dest: TComponent): Boolean;
  begin
    Result := True;
    if not IsOverridden then Exit;
    Dest.Reset;
    { it is to be taken away: Dest stays without a value }
    if not Source.HasValue then Exit;
    Dest.Start := Utf8Buffer.Length;
    Result := ConvertUtf16ToUtf8(Source, Utf8Buffer);
    Dest.Len := Utf8Buffer.Length - Dest.Start;
  end;

var V: TStringView;
begin
  Result := Prepare(Repl.IsSchemeOverridden, Repl.MaybeScheme, Overridden.Components.Scheme);
  Result := Prepare(Repl.IsUsernameOverridden, Repl.MaybeUsername, Overridden.Components.Username) and Result;
  Result := Prepare(Repl.IsPasswordOverridden, Repl.MaybePassword, Overridden.Components.Password) and Result;
  Result := Prepare(Repl.IsHostOverridden, Repl.MaybeHost, Overridden.Components.Host) and Result;
  Result := Prepare(Repl.IsPortOverridden, Repl.MaybePort, Overridden.Components.Port) and Result;
  Result := Prepare(Repl.IsPathOverridden, Repl.MaybePath, Overridden.Components.Path) and Result;
  Result := Prepare(Repl.IsQueryOverridden, Repl.MaybeQuery, Overridden.Components.Query) and Result;
  Result := Prepare(Repl.IsRefOverridden, Repl.MaybeRef, Overridden.Components.Ref) and Result;
  { only now, as the buffer moves while it grows }
  V := Utf8Buffer.View;
  if Repl.IsSchemeOverridden then Overridden.Sources.Scheme := V;
  if Repl.IsUsernameOverridden then Overridden.Sources.Username := V;
  if Repl.IsPasswordOverridden then Overridden.Sources.Password := V;
  if Repl.IsHostOverridden then Overridden.Sources.Host := V;
  if Repl.IsPortOverridden then Overridden.Sources.Port := V;
  if Repl.IsPathOverridden then Overridden.Sources.Path := V;
  if Repl.IsQueryOverridden then Overridden.Sources.Query := V;
  if Repl.IsRefOverridden then Overridden.Sources.Ref := V;
end;

{ ---------------------------------------------- what is only there once --- }

function CanonicalSchemeChar(Ch: WideChar): AnsiChar;
begin
  case Ch of
    'a'..'z', '0'..'9', '+', '-', '.': Result := AnsiChar(Ord(Ch));
    { 32 is the distance from the large letters to the small ones }
    'A'..'Z': Result := AnsiChar(Ord(Ch) + 32);
  else
    Result := #0;
  end;
end;

function DefaultPortForScheme(const Scheme: TStringView): LongInt;
{ the encrypted ones share one port, as the plain ones do }
begin
  if (Scheme = SV(kHttpsScheme)) or (Scheme = SV(kWssScheme)) then Result := 443
  else if (Scheme = SV(kHttpScheme)) or (Scheme = SV(kWsScheme)) then Result := 80
  else if Scheme = SV(kFtpScheme) then Result := 21
  else Result := PORT_UNSPECIFIED;
end;

procedure AppendIPv4Address(Address: PByte; var Output: TCanonOutput);
var I: LongInt;
begin
  for I := 0 to 3 do
  begin
    if I > 0 then Output.PushBack('.');
    Output.Append(SV(NumberToString(LongInt(Address[I]))));
  end;
end;

{ the longest run of zeros, two of the eight numbers or more; the first of two
  that are as long. In bytes }
procedure ChooseIPv6ContractionRange(Address: PByte; out Range: TComponent);
var I: LongInt; Cur: TComponent; IsZero: Boolean;
begin
  { Range is the best one so far, Cur the one we are in }
  Range.Reset;
  Cur.Reset;
  I := 0;
  { two bytes a time: one of the eight numbers }
  while I < 16 do
  begin
    IsZero := (Address[I] = 0) and (Address[I + 1] = 0);
    if IsZero then
    begin
      if not Cur.IsValid then Cur := Component(I, 0);
      Inc(Cur.Len, 2);
    end;
    { a run ends with something else, or with the address }
    if not IsZero or (I = 14) then
    begin
      { a single zero is not worth it: it is written as 0 }
      if (Cur.Len > 2) and (Cur.Len > Range.Len) then Range := Cur;
      Cur.Reset;
    end;
    Inc(I, 2);
  end;
end;

procedure AppendIPv6Address(Address: PByte; var Output: TCanonOutput);
var I, X, Shift: LongInt; Range: TComponent; Begun: Boolean;
begin
  ChooseIPv6ContractionRange(Address, Range);
  I := 0;
  while I <= 14 do
    { here is the run that :: stands for }
    if (I = Range.Start) and (Range.Len > 0) then
    begin
      { :: and at the beginning, that is all }
      if I = 0 then Output.PushBack(':');
      Output.PushBack(':');
      I := Range.EndPos;
    end
    else
    begin
      { the two bytes, highest first }
      X := Address[I] shl 8 or Address[I + 1];
      Inc(I, 2);
      { zeros in front of the number are left out, but the last digit always
        stays }
      Begun := False;
      Shift := 12;
      while Shift >= 0 do
      begin
        Begun := Begun or (Shift = 0) or (X shr Shift <> 0);
        if Begun then Output.PushBack(ToLowerASCII(HexDigits[(X shr Shift) and 15]));
        Dec(Shift, 4);
      end;
      { not behind the last one; if the run comes next, this is the first half
        of its :: }
      if I < 16 then Output.PushBack(':');
    end;
end;

{ what is escaped in each part. The rest is copied as it is }
const
  { in the path }
  PATH_ESCAPE = [#0..' ', '"', '#', '<', '>', '?', '^', '`', '{'..'}', #127..#255];
  PATH_SPECIAL = PATH_ESCAPE + ['%', '.', '\'];
  REF_ESCAPE = [#0..' ', '"', '<', '>', '`', #127];
  { in the host: what may be there, what may be there if it is escaped, and
    what may not be there at all }
  HOST_ESCAPE = [' ', '*'];
  HOST_INVALID = [#0..#31, '#', '%', '/', '<', '>'..'@', '\', '^', '|', #127];
  HOST_FORBIDDEN = [#0, #9, #10, #13, ' ', '#', '/', ':', '<', '>'..'@', '['..'^', '|'];

  { 253 is all that the DNS has room for. A name may be longer here, as it
    gets shorter in other ways than its own, but not by much }
  kMaxHostLength = 253;
  kMaxHostBufferLength = kMaxHostLength * 5;

type
  { where the numbers of an IPv6 address are }
  TIPv6Parsed = record
    { where they stand in the text, up to four digits each }
    Hex: array[0..7] of TComponent;
    NumHex: LongInt;
    { before which of them the :: is, or -1 }
    Contraction: LongInt;
    { the four at the end that may be written like IPv4 }
    Ipv4: TComponent;
  end;

{ three of the four ways from one kind of character to the other: from 8 to 8
  bits, 16 to 16, and 16 to 8 }
{$define TView := TStringView}{$define TOut := TCanonOutput}{$define OUTCHAR := AnsiChar}
{$I url.url_canon_simple_host.inc}
{$define TView := TStringView16}{$define TOut := TCanonOutputW}{$define OUTCHAR := WideChar}
{$I url.url_canon_simple_host.inc}
{$define TView := TStringView16}{$define TOut := TCanonOutput}{$define OUTCHAR := AnsiChar}
{$I url.url_canon_simple_host.inc}

{ a name that is not only ASCII }
function DoIdnHost(const Host: TStringView16; CanonMode: TCanonMode; var Output: TCanonOutput): Boolean;
var OriginalLen: SizeInt; Unescaped, Wide: TCanonOutputW; HasNonAscii: Boolean;
begin
  OriginalLen := Output.Length;
  { without what is escaped, and in small letters. What is not right is found
    below }
  DoSimpleHost(Host, CanonMode, Unescaped, HasNonAscii);
  if (Unescaped.Length > kMaxHostBufferLength) or not IDNToASCII(Unescaped.View, Wide) then
  begin
    AppendInvalidNarrowString(Host, Output);
    { what was wrong is written as it came, for people to see }
    Exit(False);
  end;
  { That may have made characters that must be escaped, or that may not be
    there, out of others }
  Result := DoSimpleHost(Wide.View, CanonMode, Output, HasNonAscii);
  if HasNonAscii then
  begin
    { and it should not have left any others }
    Output.SetLength(OriginalLen);
    AppendInvalidNarrowString(Wide.View, Output);
    Result := False;
  end;
end;

{ ------------------------------------------------------- and what twice --- }

{ from here on everything is compiled for 8 bits a character, then again for
  16 }
{$define EIGHT_BIT}
{$define TView := TStringView}{$define CHAR := AnsiChar}{$define TText := RawByteString}
{$define TCanon := TCanonOutput}{$define TRepl := TReplacements}
{$I url.url_canon_etc.inc}
{$I url.url_canon_ip.inc}
{$I url.url_canon_path.inc}
{$I url.url_canon_query.inc}
{$I url.url_canon_pathurl.inc}
{$I url.url_canon_mailtourl.inc}
{$I url.url_canon_stdurl.inc}
{$I url.url_canon_fileurl.inc}
{$I url.url_canon_filesystemurl.inc}
{$I url.url_canon_non_special_url.inc}
{$I url.url_canon_relative.inc}
{$I url.url_canon_host.inc}
{$undef EIGHT_BIT}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define TText := UnicodeString}
{$define TCanon := TCanonOutputW}{$define TRepl := TReplacementsW}
{$I url.url_canon_etc.inc}
{$I url.url_canon_ip.inc}
{$I url.url_canon_path.inc}
{$I url.url_canon_query.inc}
{$I url.url_canon_pathurl.inc}
{$I url.url_canon_mailtourl.inc}
{$I url.url_canon_stdurl.inc}
{$I url.url_canon_fileurl.inc}
{$I url.url_canon_filesystemurl.inc}
{$I url.url_canon_non_special_url.inc}
{$I url.url_canon_relative.inc}
{$I url.url_canon_host.inc}

end.
