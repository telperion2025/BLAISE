{ blink.text_resource_decoder - in which character set is a page or a style
  sheet, and what is its text? After Chromium 150's
  third_party/blink/renderer/core/html/parser/: text_resource_decoder.*,
  text_resource_decoder_options.*, html_meta_charset_parser.* and the parts on
  meta elements of html_parser_idioms.*. Copyright (C) 1999 Lars Knoll,
  2003-2012 Apple Inc., 2005-2006 Alexey Proskuryakov, 2010-2025 Google Inc.
  and The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison.
  LGPL 2 or later and BSD licence, see licences/lgpl-2.txt and LICENSE.

  What is different here:
  - A text is there as a whole, and not piece by piece.
  - The language is not guessed from the bytes if nothing says what they are;
    Chromium does so for pages from the network. }
unit blink.text_resource_decoder;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses base.containers.span, blink.text_encoding;

type
  TResourceContentType = (kPlainText, kHTML, kXML, kCSS);
  { who says what the encoding is, from the one that counts least }
  TEncodingSource = (kDefault, kMetaTag, kXMLHeader, kCSSCharset, kHTTPHeader, kAutoDetected);
  TMetaCharsetDisposition = (kNotFound, kFoundInFirst1024Bytes, kFoundAfterFirst1024Bytes);

  TTextResourceDecoder = record
  private
    FContentType: TResourceContentType;
    FEncoding: TTextEncoding;
    FSource: TEncodingSource;
    FMetaCharset: TMetaCharsetDisposition;
    FSawError: Boolean;
    procedure SetEncoding(const AEncoding: TTextEncoding; ASource: TEncodingSource);
    function CheckForBOM(const Data: TByteSpan): LongInt;
    procedure CheckForCSSCharset(const Data: TByteSpan);
    procedure CheckForXMLCharset(const Data: TByteSpan);
    procedure CheckForMetaCharset(const Data: TByteSpan);
  public
    { ADefault is taken if nothing says anything else; if it is not valid, windows-1252 }
    constructor Create(AContentType: TResourceContentType; const ADefault: TTextEncoding);
    { from the head of an answer: only a byte order mark counts more }
    procedure SetEncodingOfHeader(const AEncoding: TTextEncoding);
    function Decode(const Data: TByteSpan): UnicodeString;
    property Encoding: TTextEncoding read FEncoding;
    property Source: TEncodingSource read FSource;
    property MetaCharsetDisposition: TMetaCharsetDisposition read FMetaCharset;
    property SawError: Boolean read FSawError;
  end;

{ the encoding that content="text/html; charset=utf-8" names, or nothing }
function ExtractCharset(const Value: UnicodeString): UnicodeString;

implementation

uses
  blink.string_functions, blink.qualified_name, blink.atomic_string, blink.literal_buffer, blink.segmented_string,
  blink.html_tokenizer;

type
  TKind = TResourceContentType;
  TSource = TEncodingSource;

{ Finds the encoding in a text such as "text/html; charset=utf-8". Empty if there is none. }
function ExtractCharset(const Value: UnicodeString): UnicodeString;
const
  kCharset = 'charset';
var
  Lower: UnicodeString;
  At, Last: SizeInt;
  Quote: WideChar;

  procedure SkipSpaces;
  begin
    while (At <= Length(Value)) and (Value[At] <= ' ') do Inc(At);
  end;

  function IsLast(C: WideChar): Boolean;
  begin
    if Quote <> #0 then Result := C = Quote
    else Result := (C <= ' ') or (C = '"') or (C = '''') or (C = ';');
  end;

begin
  Lower := ToAsciiLowerString(Value);
  At := 1;
  while True do
  begin
    At := Pos(UnicodeString(kCharset), Lower, At);
    if At = 0 then Exit('');
    Inc(At, Length(kCharset));
    SkipSpaces;
    if (At > Length(Value)) or (Value[At] <> '=') then Continue;
    Inc(At);
    SkipSpaces;
    if At > Length(Value) then Exit('');
    Quote := #0;
    if (Value[At] = '"') or (Value[At] = '''') then
    begin
      Quote := Value[At];
      Inc(At);
      if At > Length(Value) then Exit('');
    end;
    Last := At;
    while (Last <= Length(Value)) and not IsLast(Value[Last]) do Inc(Last);
    if (Quote <> #0) and (Last > Length(Value)) then Exit('');
    Exit(Copy(Value, At, Last - At));
  end;
end;

{ what a meta element says }
function EncodingFromMeta(Token: THTMLToken): TTextEncoding;
var
  I: LongInt;
  Name, Value, Charset: UnicodeString;
  IsContentType, HasCharset: Boolean;
begin
  IsContentType := False;
  HasCharset := False;
  Charset := '';
  for I := 0 to Token.AttributeCount - 1 do
  begin
    Name := Token.Attributes[I].Name.AsString;
    Value := Token.Attributes[I].Value.AsString;
    if Name = 'http-equiv' then
      IsContentType := IsContentType or (ToAsciiLowerString(Value) = 'content-type')
    else if Name = 'charset' then
    begin
      HasCharset := True;
      Charset := Value;
    end
    else if (Name = 'content') and not HasCharset and (ExtractCharset(Value) <> '') then
      Charset := ExtractCharset(Value);
  end;
  if HasCharset or IsContentType then Result := TTextEncoding.Create(string(Charset))
  else Result := TTextEncoding.Create('');
end;

{ ADefault holds if nothing says anything else. XML is always UTF-8 then. }
constructor TTextResourceDecoder.Create(AContentType: TResourceContentType; const ADefault: TTextEncoding);
begin
  FContentType := AContentType;
  FEncoding := ADefault;
  if AContentType = TKind.kXML then FEncoding := Utf8Encoding
  else if not ADefault.IsValid then FEncoding := Latin1Encoding;
  FSource := TSource.kDefault;
  FMetaCharset := TMetaCharsetDisposition.kNotFound;
  FSawError := False;
end;

{ ASource tells who said so, since some count for more than others. }
procedure TTextResourceDecoder.SetEncoding(const AEncoding: TTextEncoding; ASource: TEncodingSource);
begin
  { an encoding that nobody knows is as none }
  if not AEncoding.IsValid then Exit;
  FEncoding := AEncoding;
  if (ASource = TSource.kMetaTag) and (AEncoding.Name = 'x-user-defined') then FEncoding := Latin1Encoding
  else if ASource in [TSource.kMetaTag, TSource.kXMLHeader, TSource.kCSSCharset] then
    { if it were UTF-16 we could not have read that }
    FEncoding := AEncoding.ClosestByteBasedEquivalent;
  FSource := ASource;
end;

{ What the server said goes before anything in the page, except for a byte order mark. }
procedure TTextResourceDecoder.SetEncodingOfHeader(const AEncoding: TTextEncoding);
begin
  SetEncoding(AEncoding, TSource.kHTTPHeader);
end;

{ how long is it? }
function TTextResourceDecoder.CheckForBOM(const Data: TByteSpan): LongInt;
begin
  Result := 0;
  if (Data.Len >= 3) and (Data[0] = $EF) and (Data[1] = $BB) and (Data[2] = $BF) then
  begin
    SetEncoding(Utf8Encoding, TSource.kAutoDetected);
    Exit(3);
  end;
  if Data.Len < 2 then Exit;
  if (Data[0] = $FE) and (Data[1] = $FF) then SetEncoding(Utf16BigEndianEncoding, TSource.kAutoDetected)
  else if (Data[0] = $FF) and (Data[1] = $FE) then SetEncoding(Utf16LittleEndianEncoding, TSource.kAutoDetected)
  else Exit;
  Result := 2;
end;

{ the beginning, up to and with the first such byte. Empty if there is none }
function UpTo(const Data: TByteSpan; Last: AnsiChar; From: LongInt): RawByteString;
var I: SizeInt;
begin
  for I := From to Data.Len - 1 do
    if Data[I] = Ord(Last) then
    begin
      SetString(Result, PAnsiChar(Data.Data), I + 1);
      Exit;
    end;
  Result := '';
end;

function StartsWith(const Data: TByteSpan; const Text: RawByteString): Boolean;
begin
  Result := (Data.Len >= Length(Text)) and (CompareByte(Data.Data^, Text[1], Length(Text)) = 0);
end;

{ A style sheet can begin with @charset "name"; to the letter. }
procedure TTextResourceDecoder.CheckForCSSCharset(const Data: TByteSpan);
const
  kRule = '@charset "';
var
  Head: RawByteString;
begin
  { shorter ones cannot name an encoding }
  if (FSource <> TSource.kDefault) or (Data.Len <= 13) or not StartsWith(Data, kRule) then Exit;
  Head := UpTo(Data, '"', Length(kRule));
  if (Head <> '') and (Length(Head) < Data.Len) and (Data[Length(Head)] = Ord(';')) then
    SetEncoding(TTextEncoding.Create(Copy(Head, Length(kRule) + 1, Length(Head) - Length(kRule) - 1)),
      TSource.kCSSCharset);
end;

{ The encoding in <?xml version="1.0" encoding="name"?>. }
function FindXMLEncoding(const Head: RawByteString): RawByteString;
var
  At, Last: SizeInt;

  procedure SkipSpaces;
  begin
    while (At <= Length(Head)) and (Head[At] <= ' ') do Inc(At);
  end;

begin
  Result := '';
  At := Pos('encoding', Head);
  if At = 0 then Exit;
  Inc(At, 8);
  SkipSpaces;
  if (At > Length(Head)) or (Head[At] <> '=') then Exit;
  Inc(At);
  SkipSpaces;
  if (At > Length(Head)) or not (Head[At] in ['"', '''']) then Exit;
  Last := Pos(Head[At], Head, At + 1);
  if Last > 0 then Result := Copy(Head, At + 1, Last - At - 1);
end;

{ If there is a zero after each letter, or before it, the text is UTF-16. }
procedure TTextResourceDecoder.CheckForXMLCharset(const Data: TByteSpan);
var Name: RawByteString;
begin
  { shorter ones cannot name an encoding }
  if (FSource <> TSource.kDefault) or (Data.Len < 8) then Exit;
  if StartsWith(Data, '<?xml') then
  begin
    Name := FindXMLEncoding(UpTo(Data, '>', 0));
    if Name <> '' then SetEncoding(TTextEncoding.Create(Name), TSource.kXMLHeader);
  end
  else if StartsWith(Data, '<'#0'?'#0'x'#0) then SetEncoding(Utf16LittleEndianEncoding, TSource.kAutoDetected)
  else if StartsWith(Data, #0'<'#0'?'#0'x') then SetEncoding(Utf16BigEndianEncoding, TSource.kAutoDetected);
end;

{ Reads the page as if it were in windows-1252 until there is such a meta
  element, or it is clear that there is none. It goes on after the first 1024
  bytes as long as this can still be the head. }
procedure TTextResourceDecoder.CheckForMetaCharset(const Data: TByteSpan);
const
  kBytesToCheck = 1024;
  kOfHead = [kScriptTag, kNoscriptTag, kStyleTag, kLinkTag, kMetaTag, kObjectTag, kTitleTag, kBaseTag];
var
  Tokenizer: THTMLTokenizer;
  Options: THTMLParserOptions;
  Input: TSegmentedString;
  Token: THTMLToken;
  Tag: THTMLTag;
  Found: TTextEncoding;
  InHead, IsEnd: Boolean;
begin
  if FSource in [TSource.kHTTPHeader, TSource.kAutoDetected] then Exit;
  Options := Default(THTMLParserOptions);
  Tokenizer := THTMLTokenizer.Create(Options);
  try
    Input := TSegmentedString.Create(Latin1Encoding.Decode(Data));
    InHead := True;
    while True do
    begin
      Token := Tokenizer.NextToken(Input);
      if (Token = nil) or (Token.TokenType = THTMLTokenType.kEndOfFile) then Exit;
      IsEnd := Token.TokenType = THTMLTokenType.kEndTag;
      if IsEnd or (Token.TokenType = THTMLTokenType.kStartTag) then
      begin
        Tag := LookupHTMLTag(Token.Data.AsAtomicString);
        if not IsEnd and (Tag <> kUnknownTag) then
        begin
          Tokenizer.UpdateStateFor(Tag);
          if Tag = kMetaTag then
          begin
            Found := EncodingFromMeta(Token);
            if Found.IsValid then
            begin
              if Input.NumberOfCharactersConsumed <= kBytesToCheck then
                FMetaCharset := TMetaCharsetDisposition.kFoundInFirst1024Bytes
              else FMetaCharset := TMetaCharsetDisposition.kFoundAfterFirst1024Bytes;
              SetEncoding(Found, TSource.kMetaTag);
              Exit;
            end;
          end;
        end;
        if not (Tag in kOfHead) and (IsEnd or (Tag <> kHTMLTag) and (Tag <> kHeadTag)) then InHead := False;
      end;
      { The head is over and so are the 1024 bytes. }
      if not InHead and (Input.NumberOfCharactersConsumed >= kBytesToCheck) then Exit;
      Tokenizer.ClearToken;
    end;
  finally
    Tokenizer.Free;
  end;
end;

{ Finds out the encoding and makes text of the bytes. }
function TTextResourceDecoder.Decode(const Data: TByteSpan): UnicodeString;
var
  Rest: TByteSpan;
begin
  Rest := Data.Subspan(CheckForBOM(Data));
  if FContentType = TKind.kCSS then CheckForCSSCharset(Data);
  if FContentType in [TKind.kHTML, TKind.kXML] then CheckForXMLCharset(Data);
  if FContentType = TKind.kHTML then CheckForMetaCharset(Rest);
  Result := FEncoding.Decode(Rest, FSawError);
end;

end.
