{ url_canon_query.cc, for both kinds of character }

procedure CanonicalizeQuery(const Input: TView; Converter: TCharsetConverter; var Output: TCanonOutput; out OutQuery: TComponent);
var
  EightBit: TCanonOutput; I: SizeInt; V: TStringView;
  {$ifdef EIGHT_BIT}
  Utf16: TCanonOutputW;
  {$endif}
begin
  OutQuery.Reset;
  { no ? at all, which is not the same as an empty query }
  if not Input.HasValue then Exit;
  Output.PushBack('?');
  OutQuery.Start := Output.Length;
  if Converter = nil then AppendStringOfType(Input, CHAR_QUERY, Output)
  else
  begin
    {$ifdef EIGHT_BIT}
    { what is not UTF-8 becomes U+FFFD }
    ConvertUtf8ToUtf16(Input, Utf16);
    Converter.ConvertFromUtf16(Utf16.View, EightBit);
    {$else}
    Converter.ConvertFromUtf16(Input, EightBit);
    {$endif}
    V := EightBit.View;
    { bytes in the page's set: whatever may not stand in a query is escaped }
    for I := 0 to V.Len - 1 do
      if V.Data[I] in CHAR_QUERY then Output.PushBack(V.Data[I]) else AppendEscapedChar(Ord(V.Data[I]), Output);
  end;
  OutQuery.Len := Output.Length - OutQuery.Start;
end;

