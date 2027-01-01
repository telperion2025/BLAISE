{ components.autocomplete_input - what somebody means who has written something into the line with the address. After
  Chromium 150's components/omnibox/browser/autocomplete_input.cc and components/url_formatter/url_fixer.cc. Copyright
  2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: it is an address or it is not; nothing is suggested, and there is no list of what was typed
  before. All else is searched for with the search engine in SearchAddress. }
unit components.autocomplete_input;

{$mode delphi}{$H+}

interface

var
  { of the search engine: what is searched for comes at its end. This one also works without scripts }
  SearchAddress: RawByteString = 'https://html.duckduckgo.com/html/?q=';

{ The address that is to be opened. '' if there is nothing in Text }
function AddressFor(const Text: UnicodeString): RawByteString;

{ What a page is called that has no title of its own: its address without "https://" and "www.", and with letters
  instead of their numbers. Of a file it is the name alone. After NavigationEntryImpl::GetTitleForDisplay in
  content/browser/renderer_host/navigation_entry_impl.cc }
function TitleForAddress(const Address: RawByteString): UnicodeString;

implementation

uses
  Math, SysUtils, base.strings.string_view, blaise.platform, net.filename_util, net.ip_address,
    net.registry_controlled_domain, url.gurl, url.url_util;

{ Everything that has a meaning in an address, written so that it has none. }
function EscapedQuery(const Text: RawByteString): RawByteString;
const
  kHex: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  C: AnsiChar;
begin
  Result := '';
  for C in Text do
    case C of
      'a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.', '~': Result := Result + C;
      ' ': Result := Result + '+';
    else
      Result := Result + '%' + kHex[Ord(C) shr 4] + kHex[Ord(C) and 15];
    end;
end;

{ Could it be the name of a server? It is one if it is a number, if it ends in a name that is given out, or if it is this
  computer or one with a port. }
function LooksLikeHost(const Url: TGURL; HasPort: Boolean): Boolean;
begin
  Result := (Url.Host = 'localhost') or HasPort or Url.HostIsIPAddress or
    (GetRegistryLength(Url, EXCLUDE_UNKNOWN_REGISTRIES, INCLUDE_PRIVATE_REGISTRIES) > 0) and
    (GetRegistryLength(Url, EXCLUDE_UNKNOWN_REGISTRIES, INCLUDE_PRIVATE_REGISTRIES) <> kNoRegistryLength);
end;

{ Is it the name of a file or folder, written from the root on or from the folder of the person? }
function LooksLikePath(var Typed: RawByteString): Boolean;
begin
  if ((Typed = '~') or (System.Copy(Typed, 1, 2) = '~/')) and (PlatformHome <> '') then
    Typed := PlatformHome + System.Copy(Typed, 2, Length(Typed));
  Result := Typed[1] = '/';
  {$ifdef WINDOWS}
  { C:\ or C:/, or only C: }
  if (Length(Typed) >= 2) and (Typed[1] in ['A'..'Z', 'a'..'z']) and (Typed[2] = ':') and
    ((Length(Typed) = 2) or (Typed[3] in ['/', '\'])) then
    Result := True;
  {$endif}
end;

function AddressFor(const Text: UnicodeString): RawByteString;
var
  Typed, Host: RawByteString;
  Url: TGURL;
  I: SizeInt;
  HasPort: Boolean;
begin
  Typed := UTF8Encode(UnicodeString(Trim(Text)));
  if Typed = '' then Exit('');
  { one with a scheme that is known }
  Url := TGURL.Create(SV(Typed));
  if Url.IsValid and (Url.SchemeIsHTTPOrHTTPS and (Pos('://', Typed) > 0) or Url.SchemeIs('about') or
    Url.SchemeIs('data') or Url.SchemeIs('blob') or Url.SchemeIs('javascript')) then
    Exit(Typed);
  { something on this computer }
  if Url.IsValid and Url.SchemeIsFile then Exit(Url.Spec);
  if LooksLikePath(Typed) then Exit(FilePathToFileURL(Typed).Spec);
  { a question mark in front says that it is to be searched for }
  if Typed[1] = '?' then Exit(SearchAddress + EscapedQuery(RawByteString(Trim(System.Copy(Typed, 2, Length(Typed))))));
  { the name of a server ends where something else begins, and has no spaces }
  I := 1;
  while (I <= Length(Typed)) and not (Typed[I] in ['/', '?', '#']) do Inc(I);
  Host := System.Copy(Typed, 1, I - 1);
  HasPort := (Pos(':', Host) > 1) and (StrToIntDef(string(System.Copy(Host, Pos(':', Host) + 1, 10)), -1) > 0);
  if (Host <> '') and (Pos(' ', Host) = 0) and (Pos('@', Host) = 0) then
  begin
    { first the safe way. A server on this computer or in this house mostly has only the other one }
    Url := TGURL.Create(SV('https://' + Typed));
    if Url.IsValid and LooksLikeHost(Url, HasPort) then
      if (Url.Host = 'localhost') or Url.HostIsIPAddress or HasPort then Exit('http://' + Typed)
      else Exit('https://' + Typed);
  end;
  Result := SearchAddress + EscapedQuery(Typed);
end;

{ Text with its %20 as spaces, and with the letters outside of ASCII that were written as %XX. Everything else stays as
  it is, because it could change the meaning: a %2F is not a slash. }
function Readable(const Text: RawByteString): UnicodeString;
var
  Part: RawByteString;
  I, Code: LongInt;
begin
  Part := '';
  I := 1;
  while I <= Length(Text) do
  begin
    { what cannot be read as a number is no %XX }
    if (Text[I] = '%') and (I + 2 <= Length(Text)) then Code := StrToIntDef('$' + Copy(Text, I + 1, 2),
      0) else Code := 0;
    if (Code = 32) or (Code >= 128) then
    begin
      Part := Part + AnsiChar(Code);
      Inc(I, 3);
    end
    else
    begin
      Part := Part + Text[I];
      Inc(I);
    end;
  end;
  Result := UTF8Decode(Part);
  { those bytes were no letters after all }
  if UTF8Encode(Result) <> Part then Result := UTF8Decode(Text);
end;

function TitleForAddress(const Address: RawByteString): UnicodeString;
var
  Url: TGURL;
  Text: RawByteString;
  Cut: LongInt;
begin
  Text := Address;
  Url := TGURL.Create(SV(Address));
  if Url.SchemeIsFile then
  begin
    { first what follows the path goes, because there may be slashes in it too }
    Cut := Pos('?', Text);
    if Cut = 0 then Cut := Pos('#', Text);
    if (Cut > 0) and (Pos('#', Text) > 0) then Cut := Min(Cut, Pos('#', Text));
    if Cut > 0 then Text := Copy(Text, 1, Cut - 1);
    { a folder ends with a slash: then it is the name before it }
    if (Length(Text) > Length('file:///')) and (Text[Length(Text)] = '/') then SetLength(Text, Length(Text) - 1);
    Text := Copy(Text, LastDelimiter('/', Text) + 1, MaxInt);
    if Text = '' then Text := Address;
    Exit(Readable(Text));
  end;
  if Pos('https://', Text) = 1 then Text := Copy(Text, Length('https://') + 1, MaxInt)
  else if Pos('http://', Text) = 1 then Text := Copy(Text, Length('http://') + 1, MaxInt)
  else Exit(Readable(Text));
  if Pos('www.', Text) = 1 then Text := Copy(Text, Length('www.') + 1, MaxInt);
  { the slash of a page that is only a host says nothing }
  if Pos('/', Text) = Length(Text) then SetLength(Text, Length(Text) - 1);
  Result := Readable(Text);
end;

end.
