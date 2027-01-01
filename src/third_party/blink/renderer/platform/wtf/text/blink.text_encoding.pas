{ blink.text_encoding - the character set of a page or file, and its text.
  After Chromium 150's third_party/blink/renderer/platform/wtf/text/:
  text_encoding.*, text_encoding_registry.* and text_codec_utf16.*. Copyright
  (C) 2004-2012 Apple Inc. and others, 2017-2025 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt and LICENSE.

  What is different here:
  - A text is there as a whole, and not piece by piece.
  - The names are those of the WHATWG's Encoding Standard. All sets but UTF-16
    are in icu.ucnv. }
unit blink.text_encoding;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.containers.span, url.gurl;

type
  TTextEncoding = record
  private
    FName: string;
  public
    { by any of the names it can have. Not valid if there is no such encoding }
    constructor Create(const Name: string);
    function IsValid: Boolean; inline;
    { as the standard writes it }
    property Name: string read FName;
    { what a page can be in that says in its own text what it is in: UTF-8 instead of UTF-16 }
    function ClosestByteBasedEquivalent: TTextEncoding;
    { with U+FFFD for what is not right }
    function Decode(const Data: TByteSpan; out SawError: Boolean): UnicodeString; overload;
    function Decode(const Data: TByteSpan): UnicodeString; overload;
    { characters that it has not become &#1234; }
    function Encode(const Text: UnicodeString): RawByteString;
    class operator Equal(const A, B: TTextEncoding): Boolean; inline;
  end;

function Utf8Encoding: TTextEncoding;
function Utf16LittleEndianEncoding: TTextEncoding;
function Utf16BigEndianEncoding: TTextEncoding;
{ which is windows-1252 }
function Latin1Encoding: TTextEncoding;
{ an address from a page in this character set, which its query is then in }
function ResolveIn(const Base: TGURL; const Text: UnicodeString; const Charset: string): TGURL;

implementation

uses SysUtils, icu.ucnv, base.strings.string_view, url.url_canon, url.url_canon_icu;

const
  kReplacementCharacter = #$FFFD;

{ Asks the converters, which know all other names of a set as well: "latin1" and "ascii" both lead to windows-1252. }
constructor TTextEncoding.Create(const Name: string);
var Converter: UConverter;
begin
  FName := '';
  Converter := ucnv_open(Name);
  if Converter = nil then Exit;
  FName := Converter.Name;
  Converter.Free;
end;

function TTextEncoding.IsValid: Boolean;
begin
  Result := FName <> '';
end;

class operator TTextEncoding.Equal(const A, B: TTextEncoding): Boolean;
begin
  Result := A.FName = B.FName;
end;

{ Whoever could read <meta charset="utf-16"> did not need UTF-16 for it, so the page is wrong about itself. }
function TTextEncoding.ClosestByteBasedEquivalent: TTextEncoding;
begin
  if (Self = Utf16LittleEndianEncoding) or (Self = Utf16BigEndianEncoding) then Result := Utf8Encoding
  else Result := Self;
end;

{ Two bytes a character. Lead is the first half of a pair, while the second is waited for; one that never comes becomes
  U+FFFD. }
function DecodeUtf16(const Data: TByteSpan; IsLittleEndian: Boolean; out SawError: Boolean): UnicodeString;
var
  I, N: SizeInt;
  C, Lead: Word;

  procedure Add(C: WideChar);
  begin
    Inc(N);
    Result[N] := C;
    SawError := SawError or (C = kReplacementCharacter);
  end;

begin
  SawError := False;
  { Room enough for all of it, and for one wrong half at each end. }
  SetLength(Result, Data.Len div 2 + 2);
  N := 0;
  Lead := 0;
  for I := 0 to Data.Len div 2 - 1 do
  begin
    if IsLittleEndian then C := Data[2 * I] or Data[2 * I + 1] shl 8
    else C := Data[2 * I] shl 8 or Data[2 * I + 1];
    if (Lead <> 0) and (C and $FC00 = $DC00) then
    begin
      Add(WideChar(Lead));
      Add(WideChar(C));
      Lead := 0;
      Continue;
    end;
    if Lead <> 0 then Add(kReplacementCharacter);
    Lead := 0;
    case C and $FC00 of
      $D800: Lead := C;
      $DC00: Add(kReplacementCharacter);
    else
      Add(WideChar(C));
    end;
  end;
  { half a character }
  if (Lead <> 0) or Odd(Data.Len) then Add(kReplacementCharacter);
  SetLength(Result, N);
end;

{  }
function TTextEncoding.Decode(const Data: TByteSpan; out SawError: Boolean): UnicodeString;
var Converter: UConverter;
begin
  if (FName = 'UTF-16LE') or (FName = 'UTF-16BE') then Exit(DecodeUtf16(Data, FName = 'UTF-16LE', SawError));
  Result := '';
  SawError := False;
  { Sets such as HZ and ISO-2022-CN can hide a script from whoever checks a page, so the standard has them read as a
    single U+FFFD. }
  if FName = 'replacement' then
  begin
    { nothing that is in one of these sets is ever read }
    if Data.Len = 0 then Exit;
    SawError := True;
    Exit(kReplacementCharacter);
  end;
  Converter := ucnv_open(FName);
  if Converter = nil then Exit;
  SawError := not Converter.ToUnicode(Data, False, Result);
  Converter.Free;
end;

function TTextEncoding.Decode(const Data: TByteSpan): UnicodeString;
var SawError: Boolean;
begin
  Result := Decode(Data, SawError);
end;

{ What a form sends for a character that the set does not have. }
function Entity(CodePoint: LongWord): RawByteString;
begin
  Result := '&#' + IntToStr(CodePoint) + ';';
end;

{  }
function TTextEncoding.Encode(const Text: UnicodeString): RawByteString;
var Converter: UConverter;
begin
  if (FName = '') or (FName = 'UTF-8') or (FName = 'UTF-16LE') or (FName = 'UTF-16BE') or (FName = 'replacement') then
  begin
    Result := UTF8Encode(Text);
    { Otherwise Pascal would take the bytes for a text in some character set, and convert them once more when they are
      assigned. }
    SetCodePage(Result, CP_NONE, False);
    Exit;
  end;
  Result := '';
  Converter := ucnv_open(FName);
  Converter.FromUnicode(SV(Text), @Entity, Result);
  Converter.Free;
end;

var
  { of the last page that was not in UTF-8 }
  LastCharset: string;
  LastConverter: TCharsetConverter;

{ Only the query of an address is in the character set of the page. All else is always in UTF-8. }
function ResolveIn(const Base: TGURL; const Text: UnicodeString; const Charset: string): TGURL;
var
  Encoding: TTextEncoding;
begin
  if (Charset = '') or (Charset = 'UTF-8') or (Pos('?', Text) = 0) then Exit(Base.Resolve(SV(Text)));
  if Charset <> LastCharset then
  begin
    LastCharset := Charset;
    LastConverter := nil;
    Encoding := TTextEncoding.Create(Charset).ClosestByteBasedEquivalent;
    if Encoding.IsValid and not (Encoding = Utf8Encoding) and (Encoding.Name <> 'replacement') then
      { it stays, as there are few character sets }
      LastConverter := TIcuCharsetConverter.Create(ucnv_open(Encoding.Name));
  end;
  Result := Base.Resolve(SV(Text), LastConverter);
end;

function Utf8Encoding: TTextEncoding;
begin
  Result.FName := 'UTF-8';
end;

function Utf16LittleEndianEncoding: TTextEncoding;
begin
  Result.FName := 'UTF-16LE';
end;

function Utf16BigEndianEncoding: TTextEncoding;
begin
  Result.FName := 'UTF-16BE';
end;

function Latin1Encoding: TTextEncoding;
begin
  Result.FName := 'windows-1252';
end;

end.
