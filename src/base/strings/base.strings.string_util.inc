{ the part of base.strings.string_util that is the same for both kinds of
  character; TView, CHAR and TText say which. }
{$ifdef INTERFACE_PART}
{ only A to Z and a to z are changed }
function ToLowerASCII(C: CHAR): CHAR; overload; inline;
function ToUpperASCII(C: CHAR): CHAR; overload; inline;
function ToLowerASCII(const Str: TView): TText; overload;
function ToUpperASCII(const Str: TView): TText; overload;
{ below, equal to or above 0 }
function CompareCaseInsensitiveASCII(const A, B: TView): LongInt; overload;
{ the same, but for capital and small letters? }
function EqualsCaseInsensitiveASCII(const A, B: TView): Boolean; overload;

{ Output may be the string that Input looks at. True when anything changed }
function RemoveChars(const Input, Chars: TView; var Output: TText): Boolean; overload;
{ puts ReplaceWith in the place of each character that is in Chars }
function ReplaceChars(const Input, Chars, ReplaceWith: TView; var Output: TText): Boolean; overload;

{ at both ends. True if anything was trimmed }
function TrimString(const Input, TrimChars: TView; var Output: TText): Boolean; overload;
{ only a look at Input, without copying it }
function TrimString(const Input, TrimChars: TView; Positions: TTrimPositions): TView; overload;
{ all white space in between becomes one space; or nothing, when there was a
  new line in it and that is asked for }
function CollapseWhitespace(const Text: TView; TrimSequencesWithLineBreaks: Boolean): TText; overload;
{ also True for an empty text }
function ContainsOnlyChars(const Input, Characters: TView): Boolean; overload;
{ nothing above 7F }
function IsStringASCII(const Str: TView): Boolean; overload;

{ a part of Str that is shorter than SearchFor never fits }
function StartsWith(const Str, SearchFor: TView; CaseSensitivity: TCompareCase = SENSITIVE): Boolean; overload;
function EndsWith(const Str, SearchFor: TView; CaseSensitivity: TCompareCase = SENSITIVE): Boolean; overload;
{ what is left, or NoView when it does not begin or end so }
function RemovePrefix(const Str, Prefix: TView; CaseSensitivity: TCompareCase = SENSITIVE): TView; overload;
function RemoveSuffix(const Str, Suffix: TView; CaseSensitivity: TCompareCase = SENSITIVE): TView; overload;

{ A to Z and a to z }
function IsAsciiAlpha(C: CHAR): Boolean; overload; inline;
{ These are for ASCII only, whatever the language }
function IsAsciiUpper(C: CHAR): Boolean; overload; inline;
function IsAsciiLower(C: CHAR): Boolean; overload; inline;
function IsAsciiDigit(C: CHAR): Boolean; overload; inline;
function IsAsciiAlphaNumeric(C: CHAR): Boolean; overload; inline;
{ a space counts too }
function IsAsciiPrintable(C: CHAR): Boolean; overload; inline;
{ 0 to 1F, and 7F }
function IsAsciiControl(C: CHAR): Boolean; overload; inline;
{ all that can be printed, but is neither a space, a letter nor a digit }
function IsAsciiPunctuation(C: CHAR): Boolean; overload; inline;
function IsHexDigit(C: CHAR): Boolean; overload; inline;

{ the first FindThis from StartOffset on becomes ReplaceWith }
procedure ReplaceFirstSubstringAfterOffset(var Str: TText; StartOffset: SizeInt; const FindThis, ReplaceWith: TView); overload;
{ all of them do }
procedure ReplaceSubstringsAfterOffset(var Str: TText; StartOffset: SizeInt; const FindThis, ReplaceWith: TView); overload;

{ one after the other, with Separator in between }
function JoinString(const Parts: array of TText; const Separator: TView): TText; overload;
function JoinString(const Parts: array of TView; const Separator: TView): TText; overload;

{ $1 to $9 in the format are replaced by Subst[0] to [8], $$ by $. Offsets, when
  there is one, gets where each of them came, in the order of their numbers }
function ReplaceStringPlaceholders(const FormatString: TView; const Subst: array of TText;
  Offsets: Pointer { to a TSizeArray } = nil): TText; overload;
{$else}
function ToLowerASCII(C: CHAR): CHAR;
begin
  { in ASCII a small letter is 32 behind its capital }
  if (C >= 'A') and (C <= 'Z') then Result := CHAR(Ord(C) + 32) else Result := C;
end;

function ToUpperASCII(C: CHAR): CHAR;
begin
  if (C >= 'a') and (C <= 'z') then Result := CHAR(Ord(C) - 32) else Result := C;
end;

function ToLowerASCII(const Str: TView): TText;
var I: SizeInt;
begin
  Result := '';
  SetLength(Result, Str.Len);
  { strings count from 1, and views from 0 }
  for I := 0 to Str.Len - 1 do Result[I + 1] := ToLowerASCII(Str.Data[I]);
end;

function ToUpperASCII(const Str: TView): TText;
var I: SizeInt;
begin
  Result := '';
  SetLength(Result, Str.Len);
  for I := 0 to Str.Len - 1 do Result[I + 1] := ToUpperASCII(Str.Data[I]);
end;

function CompareCaseInsensitiveASCII(const A, B: TView): LongInt;
var I: SizeInt; X, Y: LongInt;
begin
  I := 0;
  while (I < A.Len) and (I < B.Len) do
  begin
    X := Ord(ToLowerASCII(A.Data[I]));
    Y := Ord(ToLowerASCII(B.Data[I]));
    { the first character that differs decides }
    if X < Y then Exit(-1);
    if X > Y then Exit(1);
    Inc(I);
  end;
  { one is the beginning of the other, or they are the same }
  if A.Len = B.Len then Result := 0 else if A.Len < B.Len then Result := -1 else Result := 1;
end;

function EqualsCaseInsensitiveASCII(const A, B: TView): Boolean;
begin
  Result := (A.Len = B.Len) and (CompareCaseInsensitiveASCII(A, B) = 0);
end;

function ReplaceChars(const Input, Chars, ReplaceWith: TView; var Output: TText): Boolean;
var I, From: SizeInt; R: TText;
begin
  { what Input looks at stays while Output changes: R is new }
  Result := False;
  R := '';
  From := 0;
  for I := 0 to Input.Len - 1 do
    if Chars.Find(Input.Data[I]) <> npos then
    { what is between the last one and this one is taken over }
    begin
      Result := True;
      R := R + Input.Substr(From, I - From).ToString + ReplaceWith.ToString;
      From := I + 1;
    end;
  { always a string of its own, even if nothing was found }
  if Result then Output := R + Input.Substr(From).ToString else Output := Input.ToString;
end;

function RemoveChars(const Input, Chars: TView; var Output: TText): Boolean;
begin
  { replaced by nothing }
  Result := ReplaceChars(Input, Chars, SV(TText('')), Output);
end;

{ where the text begins and ends without TrimChars; both 0 when there is
  nothing else }
procedure FindTrimmed(const Input, TrimChars: TView; Positions: TTrimPositions; out First, Behind: SizeInt); overload;
begin
  First := 0;
  Behind := Input.Len;
  if Positions in [TRIM_LEADING, TRIM_ALL] then
    while (First < Behind) and (TrimChars.Find(Input.Data[First]) <> npos) do Inc(First);
  if Positions in [TRIM_TRAILING, TRIM_ALL] then
    while (Behind > First) and (TrimChars.Find(Input.Data[Behind - 1]) <> npos) do Dec(Behind);
end;

function TrimStringT(const Input, TrimChars: TView; Positions: TTrimPositions; var Output: TText): TTrimPositions; overload;
var First, Behind, Length_: SizeInt; R: TText;
begin
  { kept, as Output may be the text that Input looks at }
  Length_ := Input.Len;
  FindTrimmed(Input, TrimChars, Positions, First, Behind);
  R := Input.Substr(First, Behind - First).ToString;
  Output := R;
  if Length_ = 0 then Exit(TRIM_NONE);
  { nothing is left, so the original says that all that was asked for was
    trimmed }
  if First = Behind then Exit(Positions);
  { 1 for the beginning and 2 for the end: the places in TTrimPositions }
  Result := TTrimPositions(Ord(First > 0) + 2 * Ord(Behind < Length_));
end;

function TrimString(const Input, TrimChars: TView; var Output: TText): Boolean;
begin
  Result := TrimStringT(Input, TrimChars, TRIM_ALL, Output) <> TRIM_NONE;
end;

function TrimString(const Input, TrimChars: TView; Positions: TTrimPositions): TView;
var First, Behind: SizeInt;
begin
  FindTrimmed(Input, TrimChars, Positions, First, Behind);
  Result := Input.Substr(First, Behind - First);
end;

function CollapseWhitespace(const Text: TView; TrimSequencesWithLineBreaks: Boolean): TText;
var I, Written: SizeInt; InWhitespace, AlreadyTrimmed: Boolean; C: CHAR;
begin
  Result := '';
  { it never becomes longer }
  SetLength(Result, Text.Len);
  { as if there had been some before the beginning, and dealt with }
  InWhitespace := True;
  AlreadyTrimmed := True;
  Written := 0;
  for I := 0 to Text.Len - 1 do
  begin
    C := Text.Data[I];
    if IsWhitespace(C) then
    begin
      { the first of several becomes a space, the others nothing }
      if not InWhitespace then
      begin
        InWhitespace := True;
        Inc(Written);
        Result[Written] := ' ';
      end;
      { there is a new line, so the space that was written goes away again }
      if TrimSequencesWithLineBreaks and not AlreadyTrimmed and ((C = #10) or (C = #13)) then
      begin
        AlreadyTrimmed := True;
        Dec(Written);
      end;
    end
    else
    begin
      InWhitespace := False;
      AlreadyTrimmed := False;
      Inc(Written);
      Result[Written] := C;
    end;
  end;
  { a space at the end does not stay }
  if InWhitespace and not AlreadyTrimmed then Dec(Written);
  SetLength(Result, Written);
end;

function ContainsOnlyChars(const Input, Characters: TView): Boolean;
var I: SizeInt;
begin
  for I := 0 to Input.Len - 1 do
    if Characters.Find(Input.Data[I]) = npos then Exit(False);
  Result := True;
end;

function IsStringASCII(const Str: TView): Boolean;
var P: PByte; N: SizeInt; Bits: QWord;
begin
  P := PByte(Str.Data);
  { in bytes from here on }
  N := Str.Len * SizeOf(CHAR);
  { eight words at a time, and then what is left }
  while N >= 64 do
  begin
    { all bits that are set in any of the 64 bytes; whether the text begins at a
      multiple of 8 does not matter }
    Bits := unaligned(PQWord(P)^) or unaligned(PQWord(P + 8)^) or unaligned(PQWord(P + 16)^) or
      unaligned(PQWord(P + 24)^) or unaligned(PQWord(P + 32)^) or unaligned(PQWord(P + 40)^) or
      unaligned(PQWord(P + 48)^) or unaligned(PQWord(P + 56)^);
    if Bits and NonAsciiBits <> 0 then Exit(False);
    Inc(P, 64);
    Dec(N, 64);
  end;
  Bits := 0;
  while N >= 8 do
  begin
    Bits := Bits or unaligned(PQWord(P)^);
    Inc(P, 8);
    Dec(N, 8);
  end;
  while N > 0 do
  begin
    { the last units one by one, as numbers }
    Dec(N, SizeOf(CHAR));
    Bits := Bits or QWord(Ord(Str.Data[Str.Len - 1 - N div SizeOf(CHAR)]));
  end;
  Result := Bits and NonAsciiBits = 0;
end;

function StartsWith(const Str, SearchFor: TView; CaseSensitivity: TCompareCase): Boolean;
begin
  if CaseSensitivity = SENSITIVE then Result := Str.StartsWith(SearchFor)
  { Substr gives less if Str is shorter, and then the lengths differ }
  else Result := EqualsCaseInsensitiveASCII(Str.Substr(0, SearchFor.Len), SearchFor);
end;

function EndsWith(const Str, SearchFor: TView; CaseSensitivity: TCompareCase): Boolean;
begin
  if CaseSensitivity = SENSITIVE then Result := Str.EndsWith(SearchFor)
  else Result := (SearchFor.Len <= Str.Len) and
    EqualsCaseInsensitiveASCII(Str.Substr(Str.Len - SearchFor.Len), SearchFor);
end;

function RemovePrefix(const Str, Prefix: TView; CaseSensitivity: TCompareCase): TView;
begin
  if StartsWith(Str, Prefix, CaseSensitivity) then Result := Str.Substr(Prefix.Len) else Result := TView.NoView;
end;

function RemoveSuffix(const Str, Suffix: TView; CaseSensitivity: TCompareCase): TView;
begin
  if EndsWith(Str, Suffix, CaseSensitivity) then Result := Str.Substr(0, Str.Len - Suffix.Len) else Result := TView.NoView;
end;

function IsAsciiAlpha(C: CHAR): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z'));
end;

function IsAsciiUpper(C: CHAR): Boolean;
begin
  Result := (C >= 'A') and (C <= 'Z');
end;

function IsAsciiLower(C: CHAR): Boolean;
begin
  Result := (C >= 'a') and (C <= 'z');
end;

function IsAsciiDigit(C: CHAR): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsAsciiAlphaNumeric(C: CHAR): Boolean;
begin
  Result := IsAsciiAlpha(C) or IsAsciiDigit(C);
end;

function IsAsciiPrintable(C: CHAR): Boolean;
begin
  Result := (C >= ' ') and (C <= '~');
end;

function IsAsciiControl(C: CHAR): Boolean;
begin
  Result := (Ord(C) <= $1F) or (Ord(C) = $7F);
end;

function IsAsciiPunctuation(C: CHAR): Boolean;
begin
  Result := (Ord(C) > $20) and (Ord(C) < $7F) and not IsAsciiAlphaNumeric(C);
end;

function IsHexDigit(C: CHAR): Boolean;
begin
  Result := ((C >= '0') and (C <= '9')) or ((C >= 'A') and (C <= 'F')) or ((C >= 'a') and (C <= 'f'));
end;

{ where FindThis begins in Str, counted from 0, at Start or behind it }
function FindIn(const Str, FindThis: TView; Start: SizeInt): SizeInt; overload;
var I: SizeInt;
begin
  { the loop does not run at all if FindThis is longer than Str }
  for I := Start to Str.Len - FindThis.Len do
    if (Str.Data[I] = FindThis.Data[0]) and
      (CompareByte(Str.Data[I], FindThis.Data^, FindThis.Len * SizeOf(CHAR)) = 0) then Exit(I);
  Result := npos;
end;

procedure ReplaceSubstrings(var Str: TText; StartOffset: SizeInt; const FindThis, ReplaceWith: TView; All: Boolean); overload;
var Matches: array of SizeInt; N, I, From: SizeInt; Old: TView; Dest: ^CHAR; R: TText;

  procedure Copy_(const V: TView);
  begin
    Move(V.Data^, Dest^, V.Len * SizeOf(CHAR));
    Inc(Dest, V.Len);
  end;

begin
  { nothing would be found everywhere }
  if FindThis.Len <= 0 then Exit;
  Old := SV(Str);
  Matches := nil;
  N := 0;
  { first find all of them, and only then make the new string, once and with its
    right length }
  I := FindIn(Old, FindThis, StartOffset);
  while I <> npos do
  begin
    if N = Length(Matches) then SetLength(Matches, N * 2 + 8);
    Matches[N] := I;
    Inc(N);
    if not All then Break;
    I := FindIn(Old, FindThis, I + FindThis.Len);
  end;
  if N = 0 then Exit;
  { R is new, so ReplaceWith may be a part of Str }
  R := '';
  SetLength(R, Old.Len + N * (ReplaceWith.Len - FindThis.Len));
  Dest := Pointer(R);
  From := 0;
  for I := 0 to N - 1 do
  begin
    Copy_(Old.Substr(From, Matches[I] - From));
    Copy_(ReplaceWith);
    From := Matches[I] + FindThis.Len;
  end;
  { what comes after the last one }
  Copy_(Old.Substr(From));
  Str := R;
end;

procedure ReplaceFirstSubstringAfterOffset(var Str: TText; StartOffset: SizeInt; const FindThis, ReplaceWith: TView);
begin
  ReplaceSubstrings(Str, StartOffset, FindThis, ReplaceWith, False);
end;

procedure ReplaceSubstringsAfterOffset(var Str: TText; StartOffset: SizeInt; const FindThis, ReplaceWith: TView);
begin
  ReplaceSubstrings(Str, StartOffset, FindThis, ReplaceWith, True);
end;

function JoinString(const Parts: array of TView; const Separator: TView): TText;
var I: LongInt; Total: SizeInt; Dest: ^CHAR;
begin
  Result := '';
  if Length(Parts) = 0 then Exit;
  { the length first, so that memory is needed only once }
  Total := (Length(Parts) - 1) * Separator.Len;
  for I := 0 to High(Parts) do Inc(Total, Parts[I].Len);
  SetLength(Result, Total);
  Dest := Pointer(Result);
  for I := 0 to High(Parts) do
  begin
    if I > 0 then
    begin
      Move(Separator.Data^, Dest^, Separator.Len * SizeOf(CHAR));
      Inc(Dest, Separator.Len);
    end;
    Move(Parts[I].Data^, Dest^, Parts[I].Len * SizeOf(CHAR));
    Inc(Dest, Parts[I].Len);
  end;
end;

function JoinString(const Parts: array of TText; const Separator: TView): TText;
var I: LongInt; Views: array of TView;
begin
  Views := nil;
  SetLength(Views, Length(Parts));
  { looks at them, so nothing is copied twice }
  for I := 0 to High(Parts) do Views[I] := SV(Parts[I]);
  Result := JoinString(Views, Separator);
end;

function ReplaceStringPlaceholders(const FormatString: TView; const Subst: array of TText; Offsets: Pointer): TText;
var
  I, N, K: SizeInt; Index: LongInt;
  Found: array of record Parameter: LongInt; Offset: SizeInt; end;
  Where: ^TSizeArray absolute Offsets;
begin
  { there is one digit, so 1 to 9 is all there can be }
  Assert(Length(Subst) < 10);
  Result := '';
  Found := nil;
  I := 0;
  while I < FormatString.Len do
  begin
    { also a $ at the very end is left out, as nothing follows it }
    if FormatString.Data[I] <> '$' then Result := Result + FormatString.Data[I]
    else if I + 1 < FormatString.Len then
    begin
      Inc(I);
      if FormatString.Data[I] = '$' then
      begin
        { $$ is $, $$$ is $$ and so on }
        while (I < FormatString.Len) and (FormatString.Data[I] = '$') do
        begin
          Result := Result + '$';
          Inc(I);
        end;
        { the Inc at the end of the loop goes to the next character }
        Dec(I);
      end
      else if (FormatString.Data[I] >= '1') and (FormatString.Data[I] <= '9') then
      begin
        { anything else behind a $ is left out with it }
        Index := Ord(FormatString.Data[I]) - Ord('1');
        if Offsets <> nil then
        begin
          { in the order of the parameters, and of coming for one of them }
          N := Length(Found);
          SetLength(Found, N + 1);
          K := N;
          while (K > 0) and (Found[K - 1].Parameter > Index) do
          begin
            Found[K] := Found[K - 1];
            Dec(K);
          end;
          Found[K].Parameter := Index;
          Found[K].Offset := Length(Result);
        end;
        { a number without a text for it gives nothing }
        if Index < Length(Subst) then Result := Result + Subst[Index];
      end;
    end;
    Inc(I);
  end;
  if Offsets <> nil then
  begin
    { what Offsets had already stays }
    N := Length(Where^);
    SetLength(Where^, N + Length(Found));
    for K := 0 to High(Found) do Where^[N + K] := Found[K].Offset;
  end;
end;
{$endif}
