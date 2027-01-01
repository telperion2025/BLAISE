{ url.url_canon_icu - what a page's character set makes of a query. Ported from
  url/url_canon_icu.h and .cc, Chromium 150.0.7871.323. Copyright 2013 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE. }
unit url.url_canon_icu;

{$mode delphi}{$H+}

interface

uses base.strings.string_view, icu.ucnv, url.url_canon;

type
  { What the set has not becomes &#1234; with all but the number escaped, as
    Netscape did it. Does not free the converter. }
  TIcuCharsetConverter = class(TCharsetConverter)
  private
    FConverter: UConverter;
  public
    constructor Create(Converter: UConverter);
    procedure ConvertFromUtf16(const Input: TStringView16; var Output: TCanonOutput); override;
  end;

implementation

uses SysUtils;

function AppendURLEscapedChar(CodePoint: LongWord): RawByteString;
begin
  { %26%23 is &# and %3B is ; }
  Result := '%26%23' + IntToStr(CodePoint) + '%3B';
end;

constructor TIcuCharsetConverter.Create(Converter: UConverter);
begin
  inherited Create;
  FConverter := Converter;
end;

procedure TIcuCharsetConverter.ConvertFromUtf16(const Input: TStringView16; var Output: TCanonOutput);
var
  Converted: RawByteString;
begin
  Converted := '';
  { the function is called for each character that the set does not have }
  FConverter.FromUnicode(Input, @AppendURLEscapedChar, Converted);
  Output.Append(SV(Converted));
end;

end.
