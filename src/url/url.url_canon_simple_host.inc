{ url_canon_host.cc: DoSimpleHost, from TView to TOut, of which there are
  three. A name that has nothing in it but ASCII, and what is escaped. What is
  not ASCII is written as it is, and HasNonAscii says so }
function DoSimpleHost(const Host: TView; CanonMode: TCanonMode; var Output: TOut; out HasNonAscii: Boolean): Boolean; overload;
var I: SizeInt; Source: LongWord; B: Byte; C: AnsiChar;
begin
  HasNonAscii := False;
  Result := True;
  I := 0;
  while I < Host.Len do
  begin
    Source := Ord(Host.Data[I]);
    if Source = Ord('%') then
      { what is escaped counts as what it stands for, so %41 is a }
      if DecodeEscaped(Host, I, B) then Source := B
      else
      { a % without two digits behind it }
      begin
        AppendEscapedChar(Ord('%'), Output);
        Result := False;
        Inc(I);
        Continue;
      end;
    if Source < $80 then
    begin
      C := AnsiChar(Source);
      if C in HOST_INVALID then
      begin
        AppendEscapedChar(Source, Output);
        Result := False;
      end
      else if C in HOST_ESCAPE then
      begin
        AppendEscapedChar(Source, Output);
        { a space is escaped, and by a newer rule it would be an error }
        if (C = ' ') and kDisallowSpaceCharacterInURLHostParsing and (CanonMode <> TCanonMode.kFileURL) then
          Result := False;
      end
      { there are no large letters in the names of computers }
      else Output.PushBack(OUTCHAR(Ord(ToLowerASCII(C))));
    end
    else
    { left for the international rules, which are the caller's business }
    begin
      Output.PushBack(OUTCHAR(Source));
      HasNonAscii := True;
    end;
    Inc(I);
  end;
end;

