{ url_canon_ip.h and .cc, for both kinds of character }

{ one of the numbers between the dots: decimal, 0 and octal, or 0x and
  hexadecimal }
function IPv4ComponentToNumber(const Comp: TView; out Number: LongWord): TFamily; overload;
var I: SizeInt; Base_, D: LongInt; Num: QWord; MayBeBrokenOctal: Boolean;
begin
  Number := 0;
  { nothing between two dots }
  if Comp.Empty then Exit(TFamily.NEUTRAL);
  Base_ := 10;
  I := 0;
  { 0 alone is decimal; with more behind it, the 0 or 0x says which system }
  if (Comp[0] = '0') and (Comp.Len > 1) then
    if (Comp[1] = 'X') or (Comp[1] = 'x') then
    begin
      Base_ := 16;
      I := 2;
    end
    else
    begin
      Base_ := 8;
      I := 1;
    end;
  MayBeBrokenOctal := False;
  Num := 0;
  while I < Comp.Len do
  begin
    { a letter that is in no number: then this is a name }
    if not IsHexDigit(Comp[I]) then Exit(TFamily.NEUTRAL);
    D := HexDigitToInt(Comp[I]);
    if D >= Base_ then
      { an 8 or a 9 in an octal number: not a name either. But a letter may
        still make it one }
      if D <= 9 then MayBeBrokenOctal := True else Exit(TFamily.NEUTRAL);
    { more than 32 bits is enough to know }
    if Num <= High(LongWord) then Num := Num * LongWord(Base_) + LongWord(D);
    Inc(I);
  end;
  if MayBeBrokenOctal or (Num > High(LongWord)) then Exit(TFamily.BROKEN);
  Number := Num;
  Result := TFamily.IPV4;
end;

{ One to four numbers; the last one fills all the bytes that are left. If the
  last one is a number, but the whole is not right, it is no name either }
function IPv4AddressToNumber(Host: TView; Address: PByte; out NumIpv4Components: LongInt): TFamily;
var Values: array[0..3] of LongWord; Existing, I: LongInt; Cur, CurEnd: SizeInt; Last: LongWord; Family: TFamily;
begin
  NumIpv4Components := 0;
  { one dot at the end is allowed, as in any name of a host }
  if not Host.Empty and (Host.Back = '.') then Host := Host.Substr(0, Host.Len - 1);
  if Host.Empty then Exit(TFamily.NEUTRAL);
  { from the end, as that is what decides }
  Existing := 0;
  CurEnd := Host.Len;
  Cur := CurEnd;
  repeat
    { back to the dot before this number }
    while (Cur > 0) and (Host[Cur - 1] <> '.') do Dec(Cur);
    Family := IPv4ComponentToNumber(Host.Substr(Cur, CurEnd - Cur), Values[Existing]);
    { the last part is no number, so the whole is a name }
    if (Family = TFamily.NEUTRAL) and (Existing = 0) then Exit(TFamily.NEUTRAL);
    { but if the last one is, the others must be, too }
    if Family <> TFamily.IPV4 then Exit(TFamily.BROKEN);
    Inc(Existing);
    if Cur = 0 then Break;
    { there is a fifth part }
    if Existing = 4 then Exit(TFamily.BROKEN);
    { over the dot }
    Dec(Cur);
    CurEnd := Cur;
  until False;
  { all but the last stand for one byte each. Values has them from the end }
  for I := Existing - 1 downto 1 do
  begin
    if Values[I] > 255 then Exit(TFamily.BROKEN);
    Address[Existing - I - 1] := Values[I];
  end;
  { the last one fills the rest: 127.1 is 127.0.0.1 }
  Last := Values[0];
  for I := 3 downto Existing - 1 do
  begin
    Address[I] := Last and 255;
    Last := Last shr 8;
  end;
  { it was too big for the bytes that were left }
  if Last <> 0 then Exit(TFamily.BROKEN);
  NumIpv4Components := Existing;
  Result := TFamily.IPV4;
end;

function ParseIPv6(const Host: TView; out Parsed: TIPv6Parsed): Boolean; overload;
var I, EndPos, CurBegin, Len: SizeInt; IsColon, IsContraction: Boolean;
begin
  Parsed.NumHex := 0;
  Parsed.Contraction := -1;
  Parsed.Ipv4.Reset;
  if Host.Empty then Exit(False);
  EndPos := Host.Len;
  CurBegin := 0;
  I := 0;
  repeat
    { one step for each character, and one more for the end }
    IsColon := (I < EndPos) and (Host[I] = ':');
    IsContraction := IsColon and (I < EndPos - 1) and (Host[I + 1] = ':');
    { a number ends here }
    if IsColon or (I = EndPos) then
    begin
      Len := I - CurBegin;
      { at most four digits each }
      if Len > 4 then Exit(False);
      if Len = 0 then
      begin
        { only with :: at the beginning or at the end }
        if not ((IsContraction and (I = 0)) or ((I = EndPos) and (Parsed.Contraction = Parsed.NumHex))) then Exit(False);
      end
      else
      begin
        if Parsed.NumHex >= 8 then Exit(False);
        Parsed.Hex[Parsed.NumHex] := Component(CurBegin, Len);
        Inc(Parsed.NumHex);
      end;
    end;
    if I = EndPos then Break;
    if IsContraction then
    begin
      { only once }
      if Parsed.Contraction <> -1 then Exit(False);
      Parsed.Contraction := Parsed.NumHex;
      Inc(I);
    end;
    { the next number begins behind the colon }
    if IsColon then CurBegin := I + 1
    { not hexadecimal, so what began here can only be IPv4, up to the end }
    else if not IsHexDigit(Host[I]) then
    begin
      if (Ord(Host[I]) >= $80) or not (AnsiChar(Ord(Host[I])) in CHAR_IPV4) then Exit(False);
      Parsed.Ipv4 := MakeRange(CurBegin, EndPos);
      Break;
    end;
    Inc(I);
  until False;
  Result := True;
end;

function IPv6AddressToNumber(const Host: TView; Address: PByte): Boolean;
var
  Trimmed: TView; Parsed: TIPv6Parsed; Count, Gap, I, J, Cur, NumIpv4: LongInt; K: SizeInt; Number: LongWord;
begin
  if Host.Empty or (Host.Front <> '[') or (Host.Back <> ']') or (Host.Len < 2) then Exit(False);
  Trimmed := Host.Substr(1, Host.Len - 2);
  if not ParseIPv6(Trimmed, Parsed) then Exit(False);
  { 16 bytes, of which :: is two or more }
  Count := Parsed.NumHex * 2;
  if Parsed.Ipv4.IsValid then Inc(Count, 4);
  Gap := 0;
  if Parsed.Contraction <> -1 then
  begin
    Gap := 16 - Count;
    if Gap < 2 then Gap := 2;
  end;
  { with :: it may come to more than 16, and without it must be all of them }
  if Count + Gap <> 16 then Exit(False);
  Cur := 0;
  { one step more than there are numbers, for a :: at the end }
  for I := 0 to Parsed.NumHex do
  begin
    { the zeros that :: stands for }
    if I = Parsed.Contraction then
      for J := 1 to Gap do
      begin
        Address[Cur] := 0;
        Inc(Cur);
      end;
    if I < Parsed.NumHex then
    begin
      Number := 0;
      { four bits for each digit; there are at most four }
      for K := Parsed.Hex[I].Start to Parsed.Hex[I].EndPos - 1 do Number := Number shl 4 or HexDigitToInt(Trimmed[K]);
      { in the order of the net, the high byte first }
      Address[Cur] := Number shr 8;
      Address[Cur + 1] := Number and 255;
      Inc(Cur, 2);
    end;
  end;
  if Parsed.Ipv4.IsValid then
  begin
    { all four must be there, and no dot behind them }
    if IPv4AddressToNumber(Parsed.Ipv4.AsViewOn(Trimmed), Address + Cur, NumIpv4) <> TFamily.IPV4 then Exit(False);
    if (NumIpv4 <> 4) or (Trimmed[Parsed.Ipv4.EndPos - 1] = '.') then Exit(False);
  end;
  Result := True;
end;

{ False: neither right nor wrong, but something else }
function DoCanonicalizeIPv4Address(const Host: TView; var Output: TCanonOutput; var HostInfo: TCanonHostInfo): Boolean; overload;
begin
  HostInfo.Family := IPv4AddressToNumber(Host, @HostInfo.Address, HostInfo.NumIpv4Components);
  Result := HostInfo.Family <> TFamily.NEUTRAL;
  { a name, or broken: nothing is written }
  if HostInfo.Family <> TFamily.IPV4 then Exit;
  HostInfo.OutHost.Start := Output.Length;
  AppendIPv4Address(@HostInfo.Address, Output);
  HostInfo.OutHost.Len := Output.Length - HostInfo.OutHost.Start;
end;

procedure CanonicalizeIPv6Address(const Host: TView; var Output: TCanonOutput; var HostInfo: TCanonHostInfo);
var I: SizeInt;
begin
  if not IPv6AddressToNumber(Host, @HostInfo.Address) then
  begin
    { no name has any of these }
    HostInfo.Family := TFamily.NEUTRAL;
    for I := 0 to Host.Len - 1 do
      if (Host[I] = '[') or (Host[I] = ']') or (Host[I] = ':') then HostInfo.Family := TFamily.BROKEN;
    Exit;
  end;
  HostInfo.OutHost.Start := Output.Length;
  Output.PushBack('[');
  AppendIPv6Address(@HostInfo.Address, Output);
  Output.PushBack(']');
  HostInfo.OutHost.Len := Output.Length - HostInfo.OutHost.Start;
  HostInfo.Family := TFamily.IPV6;
end;

procedure CanonicalizeIPAddress(const Host: TView; var Output: TCanonOutput; var HostInfo: TCanonHostInfo);
begin
  HostInfo.Reset;
  { IPv4 first, as it knows a name when it sees one }
  if not DoCanonicalizeIPv4Address(Host, Output, HostInfo) then CanonicalizeIPv6Address(Host, Output, HostInfo);
end;

